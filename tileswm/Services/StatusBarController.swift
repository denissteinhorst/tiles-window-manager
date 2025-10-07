import AppKit
import Combine

/// Native status bar controller using a classic NSMenu (system decides placement & style).
final class StatusBarController: NSObject, NSMenuDelegate {
    static let shared = StatusBarController()

    private let statusItem: NSStatusItem
    private let profileController = ProfileListViewController.shared
    private let profileStore = ProfileStore.shared
    private let globalStore = GlobalStore.shared
    private var cancellables = Set<AnyCancellable>()

    private override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configureStatusItem()
        rebuildMenu()
        observeProfileChanges()
        observeGlobalChanges()
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "rectangle.grid.2x2", accessibilityDescription: "TilesWM")
        button.image?.isTemplate = true
        button.toolTip = "TilesWM"
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        menu.delegate = self

        // Title / Header (attributed, no icon column impact)
        let header = NSMenuItem()
        let headerAttr = NSAttributedString(
            string: "Tiles Window Manager",
            attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold)
            ]
        )
        header.attributedTitle = headerAttr
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        // Accessibility state section
        if !globalStore.global.hasAccessibilityPerm {
            // Keep existing limited menu ordering for no-permission scenario (unchanged)
            let noPerm = NSMenuItem(title: "🟢No Authorization to move Windows", action: nil, keyEquivalent: "")
            noPerm.isEnabled = false
            menu.addItem(noPerm)
            let authorize = NSMenuItem(title: "🟢Authorize", action: #selector(requestAccessibility), keyEquivalent: "")
            authorize.target = self
            authorize.image = symbol("lock.open")
            menu.addItem(authorize)
            menu.addItem(.separator())
            addAction(title: "🟢Quit TilesWM", iconSystemName: "xmark", selector: #selector(quitApp), to: menu)
        } else {
            // 1. Profiles section (header + list)
            addProfilesSection(to: menu)
            // 2. Divider after profiles list
            menu.addItem(.separator())
            // 3. Profile Manager
            addAction(title: "🟢Profile Manager…", iconSystemName: "folder", selector: #selector(openProfileManager), to: menu)
            // 4. Settings
            addAction(title: "🟢Settings", iconSystemName: "gearshape", selector: #selector(openSettings), to: menu)
            // 5. About
            addAction(title: "🟢About", iconSystemName: "info.circle", selector: #selector(openAbout), to: menu)
            // 6. Divider
            menu.addItem(.separator())
            // 7. Test Alert
            addAction(title: "🟢Test Alert", iconSystemName: "exclamationmark.triangle", selector: #selector(testAlert), to: menu)
            // 8. Divider
            menu.addItem(.separator())
            // 9. Quit
            addAction(title: "🟢Quit TilesWM", iconSystemName: "xmark", selector: #selector(quitApp), to: menu)
        }

        statusItem.menu = menu
    }

    private func addProfilesSection(to menu: NSMenu) {
        // Section header (small, disabled label similar to system category headers) – now always first
        let headerItem = NSMenuItem()
        headerItem.isEnabled = false
        headerItem.attributedTitle = NSAttributedString(
            string: "🟢Profiles",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
        )
        menu.addItem(headerItem)

        // Use the raw stored order (insertion / persisted order) to match Profile Manager exactly
        for profile in profileStore.profiles {
            let item = NSMenuItem()
            item.representedObject = profile.id

            let compat = isProfileOrientationCompatible(profile)
            let isEnabled = compat.compatible

            if !compat.compatible {
                item.toolTip = compat.reason
            } else if profile.monitors.isEmpty {
                item.toolTip = "No monitors configured"
            }

            // Build attributed title with a right-aligned "Active" label when selected
            let paragraph = NSMutableParagraphStyle()
            paragraph.tabStops = [NSTextTab(textAlignment: .right, location: 260)]
            paragraph.defaultTabInterval = 260
            // Create a variant for enabled items that nudges text 1pt to the right
            let enabledParagraph = paragraph.mutableCopy() as! NSMutableParagraphStyle
            enabledParagraph.firstLineHeadIndent = 1
            enabledParagraph.headIndent = 1

            let title = NSMutableAttributedString(string: profile.name, attributes: [
                .font: NSFont.systemFont(ofSize: 13),
                .paragraphStyle: paragraph
            ])
            if profile.isActive {
                let spacer = NSAttributedString(string: "\t🟢Active", attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                    .foregroundColor: NSColor.secondaryLabelColor,
                    .paragraphStyle: paragraph
                ])
                title.append(spacer)
            }

            if isEnabled {
                // Use a standard menu item for enabled entries to allow normal hover highlight and click.
                item.action = #selector(selectProfile(_:))
                item.target = self
                item.isEnabled = true
                // Apply the 1pt indent to nudge enabled items slightly to the right
                let adjusted = NSMutableAttributedString(attributedString: title)
                adjusted.addAttributes([.paragraphStyle: enabledParagraph], range: NSRange(location: 0, length: adjusted.length))
                item.attributedTitle = adjusted
            } else {
                // Dim the text and use a custom view so the menu does not highlight on hover.
                title.addAttributes([
                    .foregroundColor: NSColor.disabledControlTextColor
                ], range: NSRange(location: 0, length: title.length))
                let view = DisabledMenuItemView(attributedText: title, toolTip: item.toolTip)
                item.view = view
                item.isEnabled = false
                // Clear action/target to be explicit.
                item.action = nil
                item.target = nil
            }

            // Ensure state = off so no checkmark column is reserved
            item.state = .off
            menu.addItem(item)
        }
    }

    private func addAction(title: String, iconSystemName: String, selector: Selector, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        if !iconSystemName.isEmpty {
            item.image = symbol(iconSystemName)
        }
        menu.addItem(item)
    }

    private func symbol(_ name: String) -> NSImage? {
        guard var img = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return nil }
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        if let configured = img.withSymbolConfiguration(config) { img = configured }
        img.isTemplate = true
        img.size = NSSize(width: 14, height: 14)
        return img
    }

    // MARK: - Actions
    @objc private func selectProfile(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let profile = profileStore.profiles.first(where: { $0.id == id }) else { return }
        ProfileListViewController.shared.setActiveProfile(profile)
        // Refresh menu to reflect checkmark immediately
        rebuildMenu()
    }

    @objc private func addProfile() { /* no longer used (manager handles) */ }

    @objc private func openProfileManager() {
        do { try SettingsViewController.shared.showWindow(initialTab: .profiles) } catch { print("Settings error: \(error)") }
    }

    @objc private func openAbout() {
        do { try AboutWindowController.shared.showWindow() } catch { print("About error: \(error)") }
    }

    @objc private func openSettings() {
        do {
            try SettingsViewController.shared.showWindow(initialTab: .general)
        } catch { print("Settings error: \(error)") }
    }

    @objc private func testAlert() {
        ErrorAlertViewController.shared.showError(
            error: NSError(domain: "TestError", code: 42, userInfo: [NSLocalizedDescriptionKey: "This is a test error"]),
            title: "Test Error Alert",
            additionalInfo: "This is additional information about the test error"
        )
    }

    @objc private func quitApp() { closeApplication() }

    @objc private func requestAccessibility() {
        AccessibilityHelper.shared.requestAccessibilityPermissionAndOpenSettings()
    }

    // MARK: - NSMenuDelegate
    func menuWillOpen(_ menu: NSMenu) {
        // Ensure menu is always up-to-date just before opening
        rebuildMenu()
    // Only refresh connection status if needed; avoid mutating saved geometry on open
    // profileController.updateMonitorStatus()
    }
    func menuDidClose(_ menu: NSMenu) {
        profileController.finalizeEdits()
    }
}

// MARK: - Observers
private extension StatusBarController {
    func observeProfileChanges() {
        profileStore.$profiles
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.rebuildMenu()
            }
            .store(in: &cancellables)
    }

    func observeGlobalChanges() {
        globalStore.$global
            .map(\.hasAccessibilityPerm)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.rebuildMenu()
            }
            .store(in: &cancellables)
    }
}

// MARK: - View-based menu item for disabled profiles (no hover highlight)
private final class DisabledMenuItemView: NSView {
    private let label = NSTextField(labelWithString: "")
    // Left padding tuned to align disabled (view-based) items with standard menu items.
    private let padding = NSEdgeInsets(top: 4, left: 13, bottom: 4, right: 8)

    init(attributedText: NSAttributedString, toolTip: String?) {
        // Provide an initial non-zero size so NSMenu can derive a row height even if it ignores intrinsic size.
        super.init(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        wantsLayer = false
        label.attributedStringValue = attributedText
        label.lineBreakMode = .byTruncatingTail
        label.usesSingleLineMode = true

        addSubview(label)

        self.toolTip = toolTip
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var intrinsicContentSize: NSSize {
        let textSize = label.intrinsicContentSize
        return NSSize(width: textSize.width + padding.left + padding.right,
                      height: max(22, textSize.height + padding.top + padding.bottom))
    }

    override var fittingSize: NSSize { intrinsicContentSize }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        // Intentionally no hover/selection background
        super.draw(dirtyRect)
    }

    override func layout() {
        super.layout()
        // Manually size the label within our bounds using padding; avoid Auto Layout to prevent layout recursion.
        let w = max(0, bounds.width - padding.left - padding.right)
        let h = max(0, bounds.height - padding.top - padding.bottom)
        // With flipped coordinates, position from top.
        label.frame = NSRect(x: padding.left, y: padding.top, width: w, height: h)
    }
}
