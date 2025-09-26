import AppKit

/// Native status bar controller using a classic NSMenu (system decides placement & style).
final class StatusBarController: NSObject, NSMenuDelegate {
    static let shared = StatusBarController()

    private let statusItem: NSStatusItem
    private let profileController = ProfileListViewController.shared
    private let profileStore = ProfileStore.shared
    private let globalStore = GlobalStore.shared

    private override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configureStatusItem()
        rebuildMenu()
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
            let noPerm = NSMenuItem(title: "No Authorization to move Windows", action: nil, keyEquivalent: "")
            noPerm.isEnabled = false
            menu.addItem(noPerm)
            let authorize = NSMenuItem(title: "Authorize", action: #selector(requestAccessibility), keyEquivalent: "")
            authorize.target = self
            authorize.image = symbol("lock.open")
            menu.addItem(authorize)
            menu.addItem(.separator())
        } else {
            // Profiles section
            addProfilesSection(to: menu)
            menu.addItem(.separator())
        }

        // Standard actions
        addAction(title: "About", iconSystemName: "info.circle", selector: #selector(openAbout), to: menu)
        addAction(title: "Settings", iconSystemName: "gearshape", selector: #selector(openSettings), to: menu)
        addAction(title: "Restart TilesWM", iconSystemName: "arrow.clockwise", selector: #selector(restartApp), to: menu)
        menu.addItem(.separator())
        addAction(title: "Test Alert", iconSystemName: "exclamationmark.triangle", selector: #selector(testAlert), to: menu)
        menu.addItem(.separator())
        addAction(title: "Quit TilesWM", iconSystemName: "xmark", selector: #selector(quitApp), to: menu)

        statusItem.menu = menu
    }

    private func addProfilesSection(to menu: NSMenu) {
        // Add a creation row if below max
        if profileStore.profiles.count < 8 {
            let add = NSMenuItem(title: "Profile Manager…", action: #selector(openProfileManager), keyEquivalent: "")
            add.target = self
            add.image = symbol("folder")
            menu.addItem(add)
            menu.addItem(.separator())
        }

        // Profile list items (custom attributed title; no checkmark alignment shift)
        for profile in profileStore.profiles.sorted(by: { $0.name.lowercased() < $1.name.lowercased() }) {
            let item = NSMenuItem()
            item.action = #selector(selectProfile(_:))
            item.target = self
            item.representedObject = profile.id
            item.toolTip = profile.monitors.isEmpty ? "No monitors configured" : nil

            // Build attributed title with a right-aligned "Active" label when selected
            let paragraph = NSMutableParagraphStyle()
            // Define a tab stop near the right edge; AppKit calculates per menu width so pick a large location.
            paragraph.tabStops = [NSTextTab(textAlignment: .right, location: 260)]
            paragraph.defaultTabInterval = 260

            let title = NSMutableAttributedString(string: profile.name, attributes: [
                .font: NSFont.systemFont(ofSize: 13),
                .paragraphStyle: paragraph
            ])
            if profile.isActive {
                let spacer = NSAttributedString(string: "\tActive", attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                    .foregroundColor: NSColor.secondaryLabelColor,
                    .paragraphStyle: paragraph
                ])
                title.append(spacer)
            }
            item.attributedTitle = title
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

    @objc private func restartApp() { restartApplication() }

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
        profileController.updateMonitorStatus()
    }
    func menuDidClose(_ menu: NSMenu) {
        profileController.finalizeEdits()
    }
}
