// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit
import Combine
import UserNotifications
import ServiceManagement

// Unified right-side column alignment used across all menu rows.
// This matches the visual column where the "Active" indicator ends (just before the divider).
fileprivate let MenuRightColumnX: CGFloat = 280
// Width reserved by NSMenu for the leading image column (icon) including native padding.
// Using a constant keeps custom views and text-only items aligned with icon-bearing rows.
fileprivate let MenuImageColumnWidth: CGFloat = 28
// Width typically reserved by NSMenu for the state/checkmark column.
fileprivate let MenuStateColumnWidth: CGFloat = 18
// Additional text inset after the image column so right-aligned elements match AppKit's text start.
fileprivate let MenuTextInsetAfterImage: CGFloat = 22

/// Native status bar controller using a classic NSMenu (system decides placement & style).
final class StatusBarController: NSObject, NSMenuDelegate {
    static let shared = StatusBarController()

    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private let profileController = ProfileListViewController.shared
    private let profileStore = ProfileStore.shared
    private let globalStore = GlobalStore.shared
    private let autostartService = AutostartService.shared
    private let notificationService = NotificationService.shared
    private var cancellables = Set<AnyCancellable>()
    private var autostartState: AutostartService.State = .unknown
    private var notificationAuthorizationStatus: UNAuthorizationStatus?
    // All right-aligned helpers (shortcuts, header link) should end at MenuRightColumnX.

    private override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        menu.delegate = self
        statusItem.menu = menu
        configureStatusItem()
        observeAutostartStatus()
        observeNotificationAuthorization()
        rebuildMenu()
        observeProfileChanges()
        observeGlobalChanges()
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        // Load a template image from the asset catalog for the status bar icon.
        // Note: NSImage(systemSymbolName:) only works with SF Symbols, not asset names.
        if let img = loadStatusBarImage() {
            button.image = img
        } else {
            // Fallback to an SF Symbol so there is always a visible icon during development
            let fallback = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: "TilesWM")
            fallback?.isTemplate = true
            button.image = fallback
        }
        button.imagePosition = .imageOnly
    // Let the system supply the standard menu bar tint (darker than .labelColor);
    // do not override tint for template images so it matches other status items.
    button.contentTintColor = nil
        button.imageScaling = .scaleProportionallyDown
        button.toolTip = "TilesWM"
    }

    private func loadStatusBarImage() -> NSImage? {
        // 1) Prefer the new dedicated imageset name: trayIcon (template glyph recommended)
        if let glyph = NSImage(named: "trayIcon") {
            glyph.isTemplate = true
            return glyph
        }
        // 2) Accept a classic 18x18 asset and treat as template for proper tinting
        if let exact = NSImage(named: "18x18") {
            exact.isTemplate = true
            return exact
        }
        // 3) Generic fallbacks; render as template and resize to standard 18pt if needed
        let fallbacks = ["StatusBarIcon", "TrayIcon", "MenuBarIcon"]
        for name in fallbacks {
            if let src = NSImage(named: name) {
                src.isTemplate = true
                return resizedForStatusBar(src)
            }
        }
        return nil
    }

    private func resizedForStatusBar(_ image: NSImage, target: CGFloat = 18) -> NSImage {
        let finalSize = NSSize(width: target, height: target)
        let newImg = NSImage(size: finalSize)
        newImg.isTemplate = image.isTemplate
        newImg.lockFocus()
        NSColor.clear.set()
        NSBezierPath(rect: NSRect(origin: .zero, size: finalSize)).fill()
        let aspect = min(target / max(1, image.size.width), target / max(1, image.size.height))
        let drawSize = NSSize(width: image.size.width * aspect, height: image.size.height * aspect)
        let drawOrigin = NSPoint(x: (target - drawSize.width)/2, y: (target - drawSize.height)/2)
        image.draw(in: NSRect(origin: drawOrigin, size: drawSize), from: .zero, operation: .sourceOver, fraction: 1.0)
        newImg.unlockFocus()
        return newImg
    }

    private func rebuildMenu() {
        menu.removeAllItems()

        // Title / Header: standard item with right-aligned external link icon, aligned to common right column
    let header = NSMenuItem()
    header.view = MenuHeaderView(title: "Tiles: Window Manager", link: "https://denissteinhorst.github.io/tiles-window-manager/")
    header.isEnabled = true
    menu.addItem(header)
        menu.addItem(.separator())

        // Accessibility state section
        if !globalStore.global.hasAccessibilityPerm {
            // Keep existing limited menu ordering for no-permission scenario (unchanged)
            let noPerm = NSMenuItem(title: LocalizationService.shared.string("menu.no_authorization"), action: nil, keyEquivalent: "")
            noPerm.isEnabled = false
            menu.addItem(noPerm)
            let authorize = NSMenuItem(title: LocalizationService.shared.string("menu.authorize"), action: #selector(requestAccessibility), keyEquivalent: "")
            authorize.target = self
            authorize.image = symbol("lock.open")
            menu.addItem(authorize)
            menu.addItem(.separator())
            addActionWithRightLabel(
                title: LocalizationService.shared.string("menu.quit"),
                rightLabel: "⌘Q",
                iconSystemName: "xmark",
                selector: #selector(quitApp),
                to: menu
            )
        } else {
            // 1. Profiles section (header + list)
            addProfilesSection(to: menu)

            // 2. Divider after profiles list
            menu.addItem(.separator())

            // 3. Conditional prompts (autostart and notifications)
            let hasPrompts = shouldShowAutostartPrompt || shouldShowNotificationPermissionPrompt
            if hasPrompts {
                if shouldShowAutostartPrompt {
                    addAutostartPromptItem(to: menu)
                }
                if shouldShowNotificationPermissionPrompt {
                    addNotificationPermissionItem(to: menu)
                }
                menu.addItem(.separator())
            }

            // 4. Edit current profile (disabled if no active profile)
            if profileStore.profiles.contains(where: { $0.isActive }) {
                addActionWithRightLabel(
                    title: LocalizationService.shared.string("menu.quick_edit_profile"),
                    rightLabel: nil,
                    iconSystemName: "square.and.pencil",
                    selector: #selector(editCurrentProfile),
                    to: menu
                )
            } else {
                let item = NSMenuItem(title: LocalizationService.shared.string("menu.edit_current_profile"), action: nil, keyEquivalent: "")
                item.isEnabled = false
                item.image = symbol("square.and.pencil")
                menu.addItem(item)
            }

            // 5. Settings
            addActionWithRightLabel(
                title: LocalizationService.shared.string("menu.settings"),
                rightLabel: nil,
                iconSystemName: "gearshape",
                selector: #selector(openSettings),
                to: menu
            )

            // 6. About
            addAction(title: LocalizationService.shared.string("menu.about"), iconSystemName: "info.circle", selector: #selector(openAbout), to: menu)

            // 7. Divider before Quit
            menu.addItem(.separator())

            // 8. Quit (show informational shortcut hint)
            addActionWithRightLabel(
                title: LocalizationService.shared.string("menu.quit"),
                rightLabel: "⌘ Q",
                iconSystemName: "xmark",
                selector: #selector(quitApp),
                to: menu
            )
        }

        // Ensure the status item references the refreshed menu instance (safe no-op after first assignment).
        statusItem.menu = menu
        menu.update()
    }

    private func refreshAutostartSnapshot() {
        guard #available(macOS 13.0, *) else {
            if autostartState != .unavailable {
                autostartState = .unavailable
            }
            return
        }

        let current = SMAppService.mainApp.status
        let mapped: AutostartService.State
        switch current {
        case .enabled:
            mapped = .enabled
        case .requiresApproval:
            mapped = .requiresApproval
        case .notRegistered:
            mapped = .disabled
        default:
            mapped = .unknown
        }

        if autostartState != mapped {
            autostartState = mapped
        }
    }

    private var shouldShowAutostartPrompt: Bool {
        switch autostartState {
        case .enabled:
            return false
        default:
            return true
        }
    }

    private var shouldShowNotificationPermissionPrompt: Bool {
        guard let status = notificationAuthorizationStatus else { return false }
        switch status {
        case .authorized, .provisional:
            return false
        default:
            return true
        }
    }

    private func addAutostartPromptItem(to menu: NSMenu) {
        let item = NSMenuItem(title: LocalizationService.shared.string("menu.enable_autostart"), action: #selector(handleAutostartRequest), keyEquivalent: "")
        item.target = self
        item.image = symbol("arrow.clockwise.circle")
        switch autostartState {
        case .unavailable:
            item.isEnabled = false
            item.toolTip = "Autostart is currently unavailable. Check Debug Logs for more details."
        case .requiresApproval:
            item.toolTip = "Additional approval might be required in Login Items."
        default:
            break
        }
        menu.addItem(item)
    }

    private func addNotificationPermissionItem(to menu: NSMenu) {
        addAction(title: LocalizationService.shared.string("menu.enable_notifications"), iconSystemName: "bell.badge", selector: #selector(handleNotificationPermissionRequest), to: menu)
    }

    private func addProfilesSection(to menu: NSMenu) {
        // Section header (small, disabled label similar to system category headers) – now always first
        let headerItem = NSMenuItem()
        headerItem.isEnabled = false
        headerItem.attributedTitle = NSAttributedString(
            string: LocalizationService.shared.string("menu.profiles"),
            attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
        )
        menu.addItem(headerItem)

    // Order profiles so that available ones show first, then unavailable, both preserving stored order
        let ordered = profileStore.profiles.sorted { $0.order < $1.order }
        let availableProfiles = ordered.filter { isProfileOrientationCompatible($0).compatible }
        let unavailableProfiles = ordered.filter { !isProfileOrientationCompatible($0).compatible }

        let displayProfiles: [Profile] = availableProfiles + unavailableProfiles

        for profile in displayProfiles {
            let item = NSMenuItem()
            item.representedObject = profile.id
            // Do not reserve an image column for any profile entries so text is flush-left without extra indentation.

            let compat = isProfileOrientationCompatible(profile)
            let isEnabled = compat.compatible

            if !compat.compatible {
                item.toolTip = compat.reason
            } else if profile.monitors.isEmpty {
                item.toolTip = LocalizationService.shared.string("menu.no_monitors_configured")
            }

            // Build attributed title with a right-aligned "Active" label when selected.
            // No image column is reserved for profiles; compensate the right column so it aligns
            // with rows that do have icons elsewhere in the menu.
            let usesImageColumn = false
            let rightColumn = MenuRightColumnX + (usesImageColumn ? 0 : MenuImageColumnWidth)
            let baseParagraph = NSMutableParagraphStyle()
            baseParagraph.tabStops = [NSTextTab(textAlignment: .right, location: rightColumn)]
            baseParagraph.defaultTabInterval = rightColumn

            let title = NSMutableAttributedString(string: profile.name, attributes: [
                .font: NSFont.systemFont(ofSize: 13),
                .paragraphStyle: baseParagraph
            ])
            if profile.isActive {
                let spacer = NSAttributedString(string: "\t" + LocalizationService.shared.string("common.status.active"), attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .regular),
                    .foregroundColor: NSColor.secondaryLabelColor,
                    .paragraphStyle: baseParagraph
                ])
                title.append(spacer)
            }

            if isEnabled {
                // Use a standard menu item for enabled entries to allow normal hover highlight and click.
                item.action = #selector(selectProfile(_:))
                item.target = self
                item.isEnabled = true
                // Keep the exact same paragraph style as other entries so the right column aligns perfectly.
                item.attributedTitle = title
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

    private func addActionWithRightLabel(title: String, rightLabel: String?, iconSystemName: String, selector: Selector, to menu: NSMenu) {
        let item = NSMenuItem()
        item.action = selector
        item.target = self
        let hasIcon = !iconSystemName.isEmpty
        if hasIcon { item.image = symbol(iconSystemName) }

        // Build an attributed title with a right-aligned muted label (like a shortcut hint)
        let paragraph = NSMutableParagraphStyle()
        // Always align to the unified column so shortcut hints end exactly at the divider like the "Active" indicator.
        paragraph.tabStops = [NSTextTab(textAlignment: .right, location: MenuRightColumnX)]
        paragraph.defaultTabInterval = MenuRightColumnX

        let titleAttr = NSMutableAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 13),
                .paragraphStyle: paragraph
            ]
        )
        if let hint = rightLabel, !hint.isEmpty {
            let hintAttr = NSAttributedString(
                string: "\t\(hint)",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .regular),
                    .foregroundColor: NSColor.secondaryLabelColor,
                    .paragraphStyle: paragraph
                ]
            )
            titleAttr.append(hintAttr)
        }
        item.attributedTitle = titleAttr
        menu.addItem(item)
    }

    // Insert spaces between characters of a shortcut display (e.g., "⌘⇧D" -> "⌘ ⇧ D").
    private func spacedShortcut(_ s: String) -> String {
        return s.map { String($0) }.joined(separator: " ")
    }

    private func symbol(_ name: String) -> NSImage? {
        guard var img = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return nil }
        // Use medium weight for all icons to ensure consistent visual weight
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        if let configured = img.withSymbolConfiguration(config) { img = configured }
        img.isTemplate = true
        img.size = NSSize(width: 14, height: 14)
        return img
    }

    // Transparent spacer image to reserve the standard icon column width for text-only rows.
    private func spacerImage() -> NSImage {
        let size = NSSize(width: 14, height: 14)
        let img = NSImage(size: size)
        img.lockFocus()
        NSColor.clear.setFill()
        NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()
        img.unlockFocus()
        img.isTemplate = true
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

    @objc private func activatePreviousProfile() {
        ProfileListViewController.shared.activatePreviousProfile()
    }

    @objc private func activateNextProfile() {
        ProfileListViewController.shared.activateNextProfile()
    }

    @objc private func editCurrentProfile() {
        // Open the profile editor directly for the active profile
        guard let activeProfile = profileStore.profiles.first(where: { $0.isActive }) else { return }
        ProfileEditorViewController.shared.showWindow(with: activeProfile)
    }

    @objc private func openAbout() {
        do { try AboutWindowController.shared.showWindow() } catch { print("About error: \(error)") }
    }

    @objc private func openSettings() {
        do {
            try SettingsViewController.shared.showWindow(initialTab: .general)
        } catch { print("Settings error: \(error)") }
    }

    @objc private func quitApp() { closeApplication() }

    @objc private func requestAccessibility() {
        AccessibilityHelper.shared.requestAccessibilityPermissionAndOpenSettings()
    }

    @objc private func handleAutostartRequest() {
        guard autostartState != .unavailable else { return }
        if autostartState == .requiresApproval {
            autostartService.openLoginItemsSettings()
            return
        }
        autostartService.enableAutostart { [weak self] result in
            guard let self else { return }
            if case .success(let state) = result, state == .requiresApproval {
                self.autostartService.openLoginItemsSettings()
            }
        }
    }

    @objc private func handleNotificationPermissionRequest() {
        switch notificationAuthorizationStatus {
        case .some(.denied):
            notificationService.openNotificationSettingsPanel()
        case .some(.notDetermined), .none:
            notificationService.requestAuthorization { [weak self] granted in
                guard let self else { return }
                if !granted {
                    self.notificationService.openNotificationSettingsPanel()
                }
            }
        default:
            break
        }
    }

    @objc private func openWebsite() {
        if let url = URL(string: "https://denissteinhorst.github.io/tiles-window-manager/") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - NSMenuDelegate
    func menuWillOpen(_ menu: NSMenu) {
        refreshAutostartSnapshot()

        if notificationAuthorizationStatus != notificationService.authorizationStatus {
            notificationAuthorizationStatus = notificationService.authorizationStatus
        }

        notificationService.refreshAuthorizationStatus { [weak self] status in
            guard let self else { return }
            if self.notificationAuthorizationStatus != status {
                self.notificationAuthorizationStatus = status
                self.rebuildMenu()
            }
        }

        autostartService.refreshStatus()

        // Ensure the initial presentation reflects the latest known states immediately.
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
    private struct GlobalMenuSnapshot: Equatable {
        let hasAccessibilityPerm: Bool
    }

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
            .map {
                GlobalMenuSnapshot(
                    hasAccessibilityPerm: $0.hasAccessibilityPerm,
                )
            }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.rebuildMenu()
            }
            .store(in: &cancellables)
    }

    func observeAutostartStatus() {
        autostartService.statePublisher
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                guard let self else { return }
                self.autostartState = state
                self.rebuildMenu()
            }
            .store(in: &cancellables)
        autostartService.refreshStatus()
    }

    func observeNotificationAuthorization() {
        notificationService.authorizationStatusPublisher
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] status in
                guard let self else { return }
                self.notificationAuthorizationStatus = status
                self.rebuildMenu()
            }
            .store(in: &cancellables)
        notificationService.refreshAuthorizationStatus()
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

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        if let s = superview {
            // Match the container width so our right-column math can hit the exact alignment.
            frame = NSRect(x: 0, y: frame.origin.y, width: s.bounds.width, height: frame.height)
            needsLayout = true
            layoutSubtreeIfNeeded()
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        // Recompute positions when the menu resizes.
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    override func viewWillDraw() {
        super.viewWillDraw()
        if let s = superview, frame.width != s.bounds.width {
            frame = NSRect(x: 0, y: frame.origin.y, width: s.bounds.width, height: frame.height)
            needsLayout = true
            layoutSubtreeIfNeeded()
        }
    }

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

// MARK: - Header view with primary-colored title and trailing website button
private final class MenuHeaderView: NSView {
    private let titleField = NSTextField(labelWithString: "")
    private let button = NSButton()
    // Slightly larger bottom padding to avoid clipping glyph descenders (e.g., "g").
    private let padding = NSEdgeInsets(top: 6, left: 10, bottom: 9, right: 10)
    private let interItemSpacing: CGFloat = 8
    private let targetURL: URL?
    // Fine-tuning to align the header button a touch left for optical alignment with tab-stop content
    private let rightEdgeNudge: CGFloat = -2

    init(title: String, link: String) {
        self.targetURL = URL(string: link)
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: 26))
        wantsLayer = false
        // Allow the header view to expand to the full menu width so trailing content can align properly.
        autoresizingMask = [.width]

        // Title: match the primary menu font size so hierarchy feels balanced.
        titleField.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        titleField.stringValue = title
        titleField.textColor = NSColor.labelColor
        titleField.lineBreakMode = .byTruncatingTail
        titleField.usesSingleLineMode = true
        titleField.cell?.usesSingleLineMode = true
    titleField.cell?.lineBreakMode = .byTruncatingTail
    titleField.cell?.truncatesLastVisibleLine = true
        titleField.isBezeled = false
        titleField.isBordered = false
        titleField.drawsBackground = false
        titleField.focusRingType = .none
        titleField.autoresizingMask = [.width]
        addSubview(titleField)

        // External website button
        button.bezelStyle = .texturedRounded
        button.image = NSImage(systemSymbolName: "arrow.up.right.square", accessibilityDescription: "Open Website")
        if let img = button.image {
            let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
            button.image = img.withSymbolConfiguration(cfg)
        }
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.toolTip = LocalizationService.shared.string("menu.open_website")
        button.target = self
        button.action = #selector(openLink)
        // Keep the button pinned to the right when the menu resizes.
        button.autoresizingMask = [.minXMargin]
        addSubview(button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var intrinsicContentSize: NSSize {
        // Let the menu decide the full row width; provide only a height. Ensure the row is tall enough for line height.
        let buttonSize = NSSize(width: 16, height: 16)
        let font = titleField.font ?? NSFont.systemFont(ofSize: 13)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let contentHeight = max(lineHeight, buttonSize.height)
        // Add a small extra height buffer for safe descender rendering.
        let height = max(28, contentHeight + padding.top + padding.bottom)
        return NSSize(width: NSView.noIntrinsicMetric, height: height)
    }

    override var fittingSize: NSSize { intrinsicContentSize }
    override var isFlipped: Bool { true }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        // Ensure subviews are re-laid out when the header view width changes with the menu.
        self.layoutSubtreeIfNeeded()
    }

    override func layout() {
        super.layout()
        let bounds = self.bounds
        let buttonSize = NSSize(width: 16, height: 16)
    // Align the header button with the same right column as other rows (hotkeys/Active indicator).
    // Account for the state/checkmark and image columns plus the native text inset.
    let contentLeftForRightColumn = padding.left + MenuStateColumnWidth + MenuImageColumnWidth + MenuTextInsetAfterImage
        let desiredRightEdge = contentLeftForRightColumn + MenuRightColumnX
        let rightEdgeLimit = bounds.maxX - padding.right
        let rightEdge = min(desiredRightEdge, rightEdgeLimit) + rightEdgeNudge
    let buttonX = rightEdge - buttonSize.width
        let availableHeight = max(0, bounds.height - padding.top - padding.bottom)
        let buttonVerticalArea = max(availableHeight, buttonSize.height)
        let buttonY = padding.top + floor((buttonVerticalArea - buttonSize.height) / 2)
    button.frame = NSRect(x: buttonX, y: buttonY, width: buttonSize.width, height: buttonSize.height)

        // Title starts without the image-column padding to remove the leading space.
        let titleX = padding.left
        let titleWidth = max(0, buttonX - interItemSpacing - titleX)
        let font = titleField.font ?? NSFont.systemFont(ofSize: 13)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let verticalArea = max(availableHeight, lineHeight)
        let centeredY = padding.top + floor((verticalArea - lineHeight) / 2)
        titleField.frame = NSRect(x: titleX, y: centeredY, width: titleWidth, height: lineHeight).integral
        window?.invalidateCursorRects(for: self)
    }

    @objc private func openLink() {
        guard let url = targetURL else { return }
        NSWorkspace.shared.open(url)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(button.frame, cursor: .pointingHand)
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        let location = convert(event.locationInWindow, from: nil)
        if !button.frame.contains(location) {
            openLink()
        }
    }
}
