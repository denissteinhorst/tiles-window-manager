// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit
import Combine

class ProfileEditorViewController: NSObject, NSWindowDelegate, ObservableObject {
    static let shared = ProfileEditorViewController()
    // Support multiple windows (one per monitor)
    private var windowControllers: [NSWindowController] = []
    private var eventMonitor: Any? // Changed from let to var
    private weak var profileController: ProfileListViewController?
    private var settingsViews: [ProfileEditorView] = []
    private var menuBarHeight: CGFloat = 0
    private var menuBarHeightByMonitorId: [String: CGFloat] = [:]
    private var cancellables = Set<AnyCancellable>()
    private var globalStoreCancellable: AnyCancellable?
    private var persistDebounceWorkItem: DispatchWorkItem?
    private let persistDebounceInterval: TimeInterval = 0.08 // ~12.5 fps commit rate during gestures

    @Published private(set) var updatedProfile: Profile?
    @Published var shouldDismiss: Bool = false

    // Replace single isWindowOpen with separate states
    static var isRegularWindowOpen = false
    static var isOverlayWindowOpen = false

    // Helper computed property for backward compatibility
    static var isWindowOpen: Bool {
        return isRegularWindowOpen // Only block for regular window
    }

    // Add error handling enum
    enum SettingsError: Error {
        case windowCreationFailed
        case profileUpdateFailed
        case invalidWindowState
    }

    // Add these properties to track gesture state
    static var isPerformingTileOperation = false
    static var lockedHighlightTileId: UUID? = nil
    private var windowObserverTimer: Timer?

    private override init() {
        super.init()
        // Remove setupGlobalStoreObservation() from init
        // It will be called only when needed for overlay mode
    }

    private func setupGlobalStoreObservation() {
        // Cancel any existing observation
        globalStoreCancellable?.cancel()

        globalStoreCancellable = GlobalStore.shared.$global
            .compactMap(\.currentActiveProfile)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] profileIdStr in
                guard let self = self,
                      let profileController = self.profileController,
                      let uuid = UUID(uuidString: profileIdStr),
                      let newProfile = profileController.profiles.first(where: { $0.id == uuid && $0.isActive }) else {
                    return
                }

                if self.updatedProfile?.id != newProfile.id {
                    self.updatedProfile = newProfile
                }
            }
    }

    func updateProfile(_ profile: Profile) {
        guard let profileController = profileController else {
            NSLog("Failed to update profile: no profile controller")
            return
        }
        // Always update local state immediately for UI responsiveness
        updatedProfile = profile
        // During interactive gestures, debounce database writes to keep UI smooth
        if ProfileEditorViewController.isPerformingTileOperation {
            scheduleDebouncedPersist(profile, controller: profileController)
        } else {
            profileController.updateProfile(profile)
        }
    }

    private func scheduleDebouncedPersist(_ profile: Profile, controller: ProfileListViewController) {
        persistDebounceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self, weak controller] in
            guard let self, let controller else { return }
            if let latest = self.updatedProfile {
                controller.updateProfile(latest)
            } else {
                controller.updateProfile(profile)
            }
        }
        persistDebounceWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + persistDebounceInterval, execute: work)
    }

    func flushDebouncedUpdate() {
        persistDebounceWorkItem?.cancel()
        persistDebounceWorkItem = nil
        if let profile = updatedProfile, let controller = profileController {
            controller.updateProfile(profile)
        }
    }

    func updateProfileAndSave() {
        if let profile = updatedProfile {
            updateProfile(profile)
        }
    }

    func createTileFromDrag(start: CGPoint?, end: CGPoint?, currentMonitor: Monitor?) {
        TileUtils.handleTileDrag(
            start: start,
            end: end,
            windowController: self,
            currentMonitor: currentMonitor
        )
    }

    func validateAndUpdateProfileName(_ newValue: String, for profile: Profile) {
        let filtered = newValue.filter { isValidProfileName($0) }
        var updatedProfile = profile
        updatedProfile.name = Profile.clampedName(filtered)
        updateProfile(updatedProfile)
    }

    func getAbsoluteX(relativeX: CGFloat, forMonitor currentMonitor: Monitor) -> CGFloat {
        guard let profile = updatedProfile else { return relativeX }
        let totalOffsetX = profile.monitors
            .filter { $0.frameX < currentMonitor.frameX }
            .reduce(into: CGFloat(0)) { sum, monitor in
                sum += CGFloat(monitor.totalWidth)
            }
        return relativeX + totalOffsetX
    }

    func getMonitorOffset(for monitor: Monitor) -> CGFloat {
        guard let profile = updatedProfile else { return 0 }
        return TileUtils.getMonitorOffset(for: monitor, in: profile)
    }

    func setupProfileObservation() {
        profileController?.$profiles
            .receive(on: DispatchQueue.main)  // Ensure updates on main thread
            .sink { [weak self] profiles in
                guard let self = self,
                      let currentProfile = self.updatedProfile,
                      let updatedProfile = profiles.first(where: { $0.id == currentProfile.id }) else {
                    return
                }
                self.updatedProfile = updatedProfile
            }
            .store(in: &cancellables)
    }

    func showWindow(with profile: Profile) {
        // Always use the ProfileListViewController.shared instance
        showWindow(with: profile, controller: ProfileListViewController.shared)
    }

    func showWindow(with profile: Profile, controller: ProfileListViewController) {
        // First ensure we're on the main thread
        if !Thread.isMainThread {
            DispatchQueue.main.async { [weak self] in
                self?.showWindow(with: profile, controller: controller)
            }
            return
        }

        do {
            // Reset state first
            resetWindowState()

            // Regular window must not react to global active profile changes
            globalStoreCancellable?.cancel()
            globalStoreCancellable = nil

            ProfileEditorViewController.isRegularWindowOpen = true
            self.profileController = controller
            WindowObserver.shared.setEnabled(false)

            // Set the profile
            self.updatedProfile = profile

            self.setupProfileObservation()

            // Create one window per connected screen
            let screens = NSScreen.screens
            guard !screens.isEmpty else { throw SettingsError.windowCreationFailed }

            for screen in screens {
                let monitor = Monitor.createFromNSScreen(screen)
                let view = ProfileEditorView(
                    profileController: controller,
                    windowController: self,
                    isOverlayMode: false,
                    targetMonitor: monitor
                )
                self.settingsViews.append(view)

                guard let window = try createWindow(with: view, on: screen) else {
                    continue
                }
                setupWindowController(with: window, on: screen)
            }

            // Focus the window under current cursor so ESC & drawing work instantly
            DispatchQueue.main.async { [weak self] in
                self?.focusInitialWindow()
            }

            // Let WindowObserver know windows are present
            WindowObserver.shared.refreshEditorWindowPresence()

            // Install a single ESC key handler to close the editor (saves via windowWillClose)
            if let existing = eventMonitor { NSEvent.removeMonitor(existing) }
            eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self = self else { return event }
                if event.keyCode == 53 { // ESC
                    // Always close the editor first; swallow event so other windows don't also react
                    self.closeWindow()
                    return nil
                }
                return event
            }

        } catch {
            ProfileEditorViewController.isRegularWindowOpen = false
            NSLog("Failed to show settings window: \(error)")
            // Clean up
            resetWindowState()
            WindowObserver.shared.refreshEditorWindowPresence()
        }
    }

    func showTransparentOverlay() {
        let controller = ProfileListViewController.shared

        // Get active profile directly from the controller instead of GlobalStore
        if let activeProfile = controller.profiles.first(where: { $0.isActive }) {
            showTransparentOverlay(profile: activeProfile, controller: controller)
        }
    }

    func showTransparentOverlay(profile: Profile, controller: ProfileListViewController) {
        // If regular window is open, don't show overlay
        if ProfileEditorViewController.isRegularWindowOpen {
            return
        }

        do {
            ProfileEditorViewController.isOverlayWindowOpen = true
            self.profileController = controller

            // Set the profile immediately before creating the view
            self.updatedProfile = profile

            // Setup global store observation only for overlay mode
            setupGlobalStoreObservation()
            setupProfileObservation()

            // Create transparent overlay per screen
            for screen in NSScreen.screens {
                let monitor = Monitor.createFromNSScreen(screen)
                let view = ProfileEditorView(
                    profileController: controller,
                    windowController: self,
                    isOverlayMode: true,
                    targetMonitor: monitor
                )
                self.settingsViews.append(view)

                guard let window = try createOverlayWindow(with: view, on: screen) else { continue }
                setupOverlayWindowController(with: window, on: screen)
            }

            // Update observer's editor window presence so it disables itself appropriately
            WindowObserver.shared.refreshEditorWindowPresence()

        } catch {
            ProfileEditorViewController.isOverlayWindowOpen = false
            NSLog("Failed to show transparent overlay: \(error)")
        }
    }

    private func createWindow(with view: ProfileEditorView, on screen: NSScreen) throws -> NSWindow? {
    // Use NSHostingView so we can embed in a container view that accepts first mouse
    let hostingView = NSHostingView(rootView: view)

        // Add this custom window class
        class KeyableWindow: NSWindow {
            override var canBecomeKey: Bool { return true }
            override var canBecomeMain: Bool { return true }
        }

    // Calculate menu bar height for this screen (primary has menu bar, others usually 0)
    let height = getMacOsTaskbarHeight(forMonitor: screen.localizedName)
    self.menuBarHeight = max(0, height)
    self.menuBarHeightByMonitorId[screen.localizedName] = self.menuBarHeight

        // Use KeyableWindow instead of NSWindow
        // Use full screen frame (not visibleFrame) so we can overlap Dock regions; we'll account for menu bar separately.
        let fullFrame = screen.frame
        let menuBarHeight = getMacOsTaskbarHeight(forMonitor: screen.localizedName)
        // Shift origin up by menu bar height to avoid drawing under the menu bar while still covering Dock area.
        let editorFrame = NSRect(x: fullFrame.origin.x,
                                 y: fullFrame.origin.y,
                                 width: fullFrame.size.width,
                                 height: fullFrame.size.height - menuBarHeight)
        let window = KeyableWindow(
            contentRect: editorFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        // Container view that opts into firstMouse so initial click + drag works without pre-activation
        class FirstMouseContainerView: NSView {
            override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        }
        let container = FirstMouseContainerView(frame: NSRect(origin: .zero, size: editorFrame.size))
        container.autoresizingMask = [.width, .height]
        window.contentView = container
        hostingView.frame = container.bounds
        hostingView.autoresizingMask = [.width, .height]
        container.addSubview(hostingView)
        window.delegate = self
        window.isReleasedWhenClosed = true
        window.acceptsMouseMovedEvents = true
        window.level = .mainMenu  // Change from .floating to .mainMenu
        window.isMovable = false
    window.collectionBehavior = [.stationary, .fullScreenAuxiliary]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.orderFrontRegardless()  // Add this line
        window.makeFirstResponder(container) // Ensure ESC + drawing work immediately

        return window
    }

    private func createOverlayWindow(with view: ProfileEditorView, on screen: NSScreen) throws -> NSWindow? {
        let controller = NSHostingController(rootView: view)

        class OverlayPanel: NSPanel {
            override var canBecomeKey: Bool { false }
            override var canBecomeMain: Bool { false }
        }

        // Use the same visible area as the editor: exclude the menu bar height for this screen
        let screenFrame = screen.frame
        let menuBarHeight = getMacOsTaskbarHeight(forMonitor: screen.localizedName)
        let adjustedFrame = NSRect(
            x: screenFrame.origin.x,
            y: screenFrame.origin.y,
            width: screenFrame.size.width,
            height: screenFrame.size.height - max(0, menuBarHeight)
        )

        let panel = OverlayPanel(
            contentRect: adjustedFrame,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false // don't defer to reduce first-show latency
        )

    // For overlay, we keep ignoresMouseEvents = true, but still set content
    panel.contentViewController = controller
        panel.backgroundColor = .clear
        panel.isOpaque = false
    // Use a higher level so Electron/Layer-backed windows don't momentarily occlude the overlay
    panel.level = .mainMenu
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.hasShadow = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false

        // Explicitly set the frame to the adjusted frame (excluding menu bar)
        panel.setFrame(adjustedFrame, display: true)

        return panel
    }

    // Modify the getter to use the centralized function
    func getMenuBarHeight() -> CGFloat {
        // Backward compatibility: single value
        return ProfileEditorViewController.isRegularWindowOpen ? getMacOsTaskbarHeight() : 0
    }

    func getMenuBarHeight(for monitor: Monitor?) -> CGFloat {
        guard ProfileEditorViewController.isRegularWindowOpen, let monitor = monitor else { return 0 }
        if let height = menuBarHeightByMonitorId[monitor.device] {
            return height
        }
        // Fallback: detect by matching NSScreen name
        if let screen = NSScreen.screens.first(where: { $0.localizedName == monitor.device }) {
            return max(0, getMacOsTaskbarHeight(forMonitor: screen.localizedName))
        }
        return 0
    }

    private func setupWindowController(with window: NSWindow, on screen: NSScreen) {
    let windowController = NSWindowController(window: window)
    self.windowControllers.append(windowController)

        // Dismiss the menu bar extra if it exists
        DispatchQueue.main.async {
            if let menuItem = NSApp.windows.first(where: { $0.className.contains("MenuBarExtraWindow") }) {
                menuItem.close()
            }
        }

        // For regular window: we already created with frame covering Dock; ensure frame is enforced (menu bar excluded via height adjustment)
        let fullScreenFrame = screen.frame
        let menuBarHeight = getMacOsTaskbarHeight(forMonitor: screen.localizedName)
        let adjusted = NSRect(x: fullScreenFrame.origin.x,
                              y: fullScreenFrame.origin.y,
                              width: fullScreenFrame.size.width,
                              height: fullScreenFrame.size.height - menuBarHeight)
        window.setFrame(adjusted, display: true)

        windowController.showWindow(nil)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            let hasVisibleSettings = NSApp.windows.contains { $0.title == Theme.Window.settings.title && $0.isVisible }
            if !hasVisibleSettings && NSApp.activationPolicy() != .accessory {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    private func setupOverlayWindowController(with window: NSWindow, on screen: NSScreen) {
    let windowController = NSWindowController(window: window)
    self.windowControllers.append(windowController)

        // For overlay, match editor's visible area by excluding the menu bar on this screen
        let screenFrame = screen.frame
        let menuBarHeight = getMacOsTaskbarHeight(forMonitor: screen.localizedName)
        let adjusted = NSRect(
            x: screenFrame.origin.x,
            y: screenFrame.origin.y,
            width: screenFrame.size.width,
            height: screenFrame.size.height - max(0, menuBarHeight)
        )
        window.setFrame(adjusted, display: true)

        // For transparent overlays we avoid grabbing key focus; non-activating panel keeps other apps frontmost.
        window.orderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            // Save profile changes
            if var profile = self.updatedProfile {
                // Filter out undersized tiles and reindex remaining tiles before saving
                for (monitorIndex, monitor) in profile.monitors.enumerated() {
                    let validTiles = monitor.tiles
                        .filter { tile in
                            let dimensions = tile.size.split(separator: "×").map { Int($0) ?? 0 }
                            guard dimensions.count == 2 else { return false }
                            return dimensions[0] > 150 && dimensions[1] > 150
                        }
                        .enumerated()
                        .map { (index, tile) -> Tile in
                            var updatedTile = tile
                            updatedTile.zIndex = index
                            return updatedTile
                        }

                    profile.monitors[monitorIndex].tiles = validTiles
                }

                // Ensure profile controller update happens on main thread
                DispatchQueue.main.async {
                    self.profileController?.updateProfile(profile)
                }
            }

            // Clean up resources
            self.cleanupResources()
        }
    }

    private func cleanupResources() {
        // Clean up event monitor with proper type handling
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
        eventMonitor = nil

        // Clean up window references
        for controller in windowControllers {
            if let window = controller.window {
                window.resignKey()
                window.resignMain()
                window.windowController = nil
                window.delegate = nil
                window.orderOut(nil)
                window.close()
            }
        }

        // Clean up timer
        windowObserverTimer?.invalidate()
        windowObserverTimer = nil

        // Update states
        ProfileEditorViewController.isRegularWindowOpen = false
        ProfileEditorViewController.isOverlayWindowOpen = false

        // Clean up observations
        globalStoreCancellable?.cancel()
        globalStoreCancellable = nil
        cancellables.removeAll()

        // Clean up references
    windowControllers.removeAll()
        profileController = nil
    settingsViews.removeAll()

        // Re-enable WindowObserver quickly so first drag-drop after closing works immediately
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            WindowObserver.shared.setEnabled(true)
        }
    }

    func closeWindow() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            // Close all managed windows
            for controller in self.windowControllers {
                controller.window?.orderOut(nil)
                controller.window?.close()
            }

            // Method 2: Find window by class name (fallback)
            if let window = NSApp.windows.first(where: {
                $0.contentViewController?.view is NSHostingView<ProfileEditorView> ||
                $0.contentView?.subviews.contains(where: { $0 is NSHostingView<ProfileEditorView> }) ?? false
            }) {
                window.orderOut(nil)
                window.close()
            }

            // Method 3: Force cleanup if window not found
            self.cleanupResources()

            // Inform WindowObserver that editor windows are gone so drag detection resumes
            WindowObserver.shared.refreshEditorWindowPresence()
        }
    }

    // Add a method to forcibly reset window state
    func resetWindowState() {
        ProfileEditorViewController.isRegularWindowOpen = false
        ProfileEditorViewController.isOverlayWindowOpen = false
        // Cancel any global observation so regular editor doesn't get overridden
        globalStoreCancellable?.cancel()
        globalStoreCancellable = nil
        windowControllers.removeAll()
        profileController = nil
        settingsViews.removeAll()
        WindowObserver.shared.refreshEditorWindowPresence()
    }

    private func onPressEscKeyCloseView(window: NSWindow, existingMonitor: Any?) -> Any? {
        // Remove any existing monitor with proper type handling
        if let monitor = existingMonitor {
            NSEvent.removeMonitor(monitor)
        }

        // Create new monitor
        return NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // ESC key
                DispatchQueue.main.async {
                    window.orderOut(nil)
                    window.close()
                }
                return nil
            }
            return event
        }
    }

    // Also add this helper method to signal tile operations
    static func beginTileOperation(tileId: UUID) {
        isPerformingTileOperation = true
        lockedHighlightTileId = tileId
        WindowObserver.shared.setEnabled(false)
    }

    static func endTileOperation() {
        isPerformingTileOperation = false
        lockedHighlightTileId = nil
        // Don't re-enable here - let the window close handler do it
        // Ensure the last in-flight changes are persisted immediately
        ProfileEditorViewController.shared.flushDebouncedUpdate()
    }

    // Focus the editor window located at the current mouse location (fallback to first window)
    private func focusInitialWindow() {
        guard !windowControllers.isEmpty else { return }
        let mouseLocation = NSEvent.mouseLocation // Global coordinate space
        let target = windowControllers.first { wc in
            if let frame = wc.window?.frame { return frame.contains(mouseLocation) }
            return false
        } ?? windowControllers.first
        if let window = target?.window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
            if let content = window.contentView { window.makeFirstResponder(content) }
            DispatchQueue.main.async {
                let hasVisibleSettings = NSApp.windows.contains { $0.title == Theme.Window.settings.title && $0.isVisible }
                if !hasVisibleSettings && NSApp.activationPolicy() != .accessory {
                    NSApp.setActivationPolicy(.accessory)
                }
            }
        }
    }

    deinit {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }
}
