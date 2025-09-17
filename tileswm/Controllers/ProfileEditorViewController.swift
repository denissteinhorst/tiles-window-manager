import SwiftUI
import AppKit
import Combine

class ProfileEditorViewController: NSObject, NSWindowDelegate, ObservableObject {
    static let shared = ProfileEditorViewController()
    private weak var windowController: NSWindowController?
    private var eventMonitor: Any? // Changed from let to var
    private weak var profileController: ProfileListViewController?
    private var settingsView: ProfileEditorView?
    private var menuBarHeight: CGFloat = 0
    private var cancellables = Set<AnyCancellable>()
    private var globalStoreCancellable: AnyCancellable?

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
            .sink { [weak self] profileName in
                guard let self = self,
                      let profileController = self.profileController,
                      let newProfile = profileController.profiles.first(where: { $0.name == profileName && $0.isActive }) else {
                    return
                }

                // Only update if it's a different profile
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
        updatedProfile = profile
        profileController.updateProfile(profile)
    }

    func updateProfileAndSave() {
        if let profile = updatedProfile {
            updateProfile(profile)
        }
    }

    func createTileFromDrag(start: CGPoint?, end: CGPoint?) {
        TileUtils.handleTileDrag(
            start: start,
            end: end,
            windowController: self,
            currentMonitor: getCurrentMonitor()
        )
    }

    func validateAndUpdateProfileName(_ newValue: String, for profile: Profile) {
        let filtered = newValue.filter { isValidProfileName($0) }
        var updatedProfile = profile
        updatedProfile.name = filtered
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

            ProfileEditorViewController.isRegularWindowOpen = true
            self.profileController = controller
            WindowObserver.shared.setEnabled(false)

            // Set the profile
            self.updatedProfile = profile

            self.setupProfileObservation()

            // Check for existing window
            if let windowController = self.windowController, let window = windowController.window {
                window.makeKeyAndOrderFront(nil)
                window.orderFrontRegardless()
                NSApp.activate(ignoringOtherApps: true)
                return
            }

            // Create new window
            let view = ProfileEditorView(
                profileController: controller,
                windowController: self,
                isOverlayMode: false
            )
            self.settingsView = view

            guard let window = try createWindow(with: view) else {
                throw SettingsError.windowCreationFailed
            }

            setupWindowController(with: window)

        } catch {
            ProfileEditorViewController.isRegularWindowOpen = false
            NSLog("Failed to show settings window: \(error)")
            // Clean up
            resetWindowState()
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

            let view = ProfileEditorView(
                profileController: controller,
                windowController: self,
                isOverlayMode: true  // Set overlay mode
            )
            self.settingsView = view

            guard let window = try createOverlayWindow(with: view) else {
                throw SettingsError.windowCreationFailed
            }

            setupOverlayWindowController(with: window)

        } catch {
            ProfileEditorViewController.isOverlayWindowOpen = false
            NSLog("Failed to show transparent overlay: \(error)")
        }
    }

    private func createWindow(with view: ProfileEditorView) throws -> NSWindow? {
        let controller = NSHostingController(rootView: view)

        // Add this custom window class
        class KeyableWindow: NSWindow {
            override var canBecomeKey: Bool { return true }
            override var canBecomeMain: Bool { return true }
        }

        // Calculate menu bar height
        if let screen = NSScreen.main {
            self.menuBarHeight = screen.frame.height - screen.visibleFrame.height
        }

        // Use KeyableWindow instead of NSWindow
        let window = KeyableWindow(
            contentRect: NSScreen.main?.visibleFrame ?? .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        window.contentViewController = controller
        window.delegate = self
        window.isReleasedWhenClosed = true
        window.makeFirstResponder(controller.view)
        window.level = .mainMenu  // Change from .floating to .mainMenu
        window.isMovable = false
        window.collectionBehavior = [.stationary, .fullScreenAuxiliary]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.orderFrontRegardless()  // Add this line

        return window
    }

    private func createOverlayWindow(with view: ProfileEditorView) throws -> NSWindow? {
        let controller = NSHostingController(rootView: view)

        class KeyablePanel: NSPanel {
            override var canBecomeKey: Bool { return true }
            override var canBecomeMain: Bool { return true }
        }

    // Determine the target screen based on current cursor position (current monitor)
    let mouseLocation = NSEvent.mouseLocation
    let targetScreen = NSScreen.screens.first(where: { NSPointInRect(mouseLocation, $0.frame) }) ?? NSScreen.main
    let screenFrame = targetScreen?.frame ?? .zero

        let panel = KeyablePanel(
            contentRect: screenFrame,  // Use full screen frame
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: true
        )

        panel.contentViewController = controller
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.hasShadow = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false

        // Explicitly set the frame to the screen's full frame
        panel.setFrame(screenFrame, display: true)

        return panel
    }

    // Modify the getter to use the centralized function
    func getMenuBarHeight() -> CGFloat {
        // For overlay mode, return 0, for regular mode return the actual height
        return ProfileEditorViewController.isRegularWindowOpen ? getMacOsTaskbarHeight() : 0
    }

    private func setupWindowController(with window: NSWindow) {
        let windowController = NSWindowController(window: window)
        self.windowController = windowController

        // Dismiss the menu bar extra if it exists
        DispatchQueue.main.async {
            if let menuItem = NSApp.windows.first(where: { $0.className.contains("MenuBarExtraWindow") }) {
                menuItem.close()
            }
        }

        // For regular window, use visibleFrame to account for menu bar
        if let screen = NSScreen.main {
            let visibleFrame = screen.visibleFrame
            window.setFrame(visibleFrame, display: true)
        }

        windowController.showWindow(nil)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        window.becomeKey()
        NSApp.activate(ignoringOtherApps: true)
    }

    private func setupOverlayWindowController(with window: NSWindow) {
        let windowController = NSWindowController(window: window)
        self.windowController = windowController

        // For overlay, use full frame of the target screen under the cursor at creation time
        let mouseLocation = NSEvent.mouseLocation
        if let targetScreen = NSScreen.screens.first(where: { NSPointInRect(mouseLocation, $0.frame) }) ?? NSScreen.main {
            window.setFrame(targetScreen.frame, display: true)
        }

        windowController.showWindow(nil)
        window.orderFrontRegardless()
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
        if let window = windowController?.window {
            window.resignKey()
            window.resignMain()
            window.windowController = nil
            window.delegate = nil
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
        windowController = nil
        profileController = nil
        settingsView = nil

        // Re-enable WindowObserver if needed
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            WindowObserver.shared.setEnabled(true)
        }
    }

    func closeWindow() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            // Method 1: Using window controller
            if let window = self.windowController?.window {
                window.orderOut(nil)
                window.close()
                return
            }

            // Method 2: Find window by class name (fallback)
            if let window = NSApp.windows.first(where: {
                $0.contentViewController?.view is NSHostingView<ProfileEditorView> ||
                $0.contentView?.subviews.contains(where: { $0 is NSHostingView<ProfileEditorView> }) ?? false
            }) {
                window.orderOut(nil)
                window.close()
                return
            }

            // Method 3: Force cleanup if window not found
            self.cleanupResources()
        }
    }

    // Add a method to forcibly reset window state
    func resetWindowState() {
        ProfileEditorViewController.isRegularWindowOpen = false
        ProfileEditorViewController.isOverlayWindowOpen = false
        windowController = nil
        profileController = nil
        settingsView = nil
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
    static func beginTileOperation() {
        isPerformingTileOperation = true
        WindowObserver.shared.setEnabled(false)
    }

    static func endTileOperation() {
        isPerformingTileOperation = false
        // Don't re-enable here - let the window close handler do it
    }

    deinit {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }
}
