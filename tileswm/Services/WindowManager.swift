import Cocoa
import ApplicationServices.HIServices
import Combine
import SwiftUI  // Add SwiftUI import for NSHostingController

class WindowManager {
    static let shared = WindowManager()

    // MARK: - Dependencies
    private let globalStore = GlobalStore.shared
    private let profileStore = ProfileStore.shared
    private var cancellables = Set<AnyCancellable>()
    private let debugStore: DebugStore
    private let profileListController = ProfileListViewController.shared

    // MARK: - Observed State
    // Using the existing Global model instead of a custom ObservedState
    private var state = Global() {
        didSet {
            // Check if monitor name changed
            if oldValue.currentMonitorName != state.currentMonitorName {
                updateCurrentMonitorTiles()
            }
            mainObserver()
        }
    }

    // ProfileStore state
    @Published private(set) var activeProfile: Profile?
    private var currentMonitorTiles: [Tile] = []

    // Helper properties
    private var observerTimer: Timer?               // Main observer timer
    private var isPreconditionMet: Bool = false     // Utility key + dragging
    private var tileMatchTimer: Timer?              // Tile matching timer
    private var lastMatchedTileId: UUID?            // Last matched tile ID
    private var currentMatchedTile: Tile?           // Current matched tile
    private var overlayWindow: NSWindow?            // Highlight overlay window
    private var lastDraggingState: Bool = false     // Last dragging state
    private var currentProfileId: UUID?             // Track current profile ID to detect changes

    init() {
        // Initialize all stored properties first
        self.debugStore = DebugStore.shared

        // Enable debug messages in DebugStore
        debugStore.isDebugEnabled = true

        // Always subscribe to GlobalStore updates so we react when permissions change at runtime
        globalStore.$global
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newGlobal in
                guard let self = self else { return }
                let previous = self.state
                self.state = newGlobal

                // Start/stop main observer when AX permission toggles
                if previous.hasAccessibilityPerm != newGlobal.hasAccessibilityPerm {
                    if newGlobal.hasAccessibilityPerm {
                        self.debugStore.addMessage(
                            source: "WindowManager",
                            message: "Accessibility permission granted — (re)starting observers",
                            group: "Informal"
                        )
                        self.startMainObserver()
                    } else {
                        self.debugStore.addMessage(
                            source: "WindowManager",
                            message: "Accessibility permission revoked — stopping observers and clearing overlays",
                            group: "Informal"
                        )
                        self.stopTileMatching()
                        self.highlightMatchingTile(state: false)
                        self.stopMainObserver()
                    }
                }

                // Handle active profile changes by name
                if let profileString = newGlobal.currentActiveProfile,
                   let uuid = UUID(uuidString: profileString),
                   let profile = self.profileStore.profiles.first(where: { $0.id == uuid }) {
                    // Check if this is a different profile
                    if self.currentProfileId != profile.id {
                        self.debugStore.addMessage(
                            source: "WindowManager",
                            message: "Profile changed from GlobalStore: \(profile.name)",
                            group: "Debug"
                        )
                        self.currentProfileId = profile.id
                        self.activeProfile = profile
                        self.handleProfileChange(profile)
                    }
                }
            }
            .store(in: &cancellables)

        // Start the main observer loop; it will early-exit when permission is missing
        startMainObserver()

        // Set initial value
        activeProfile = profileStore.getActiveProfile()
        currentProfileId = activeProfile?.id

        // Setup subscription with weak self reference and proper thread handling
        profileStore.$activeProfile
            .receive(on: DispatchQueue.main)
            .sink { [weak self] profile in
                guard let self = self else { return }

                // Only update if it's a different profile
                if let profile = profile, self.currentProfileId != profile.id {
                    self.currentProfileId = profile.id
                    self.activeProfile = profile
                    self.handleProfileChange(profile)
                } else if profile == nil && self.activeProfile != nil {
                    self.debugStore.addMessage(
                        source: "WindowManager",
                        message: "Profile set to nil",
                        group: "Debug"
                    )
                    self.currentProfileId = nil
                    self.activeProfile = nil
                    // Clear state when profile is nil
                    self.stopTileMatching()
                    self.highlightMatchingTile(state: false)
                    self.currentMatchedTile = nil
                    self.lastMatchedTileId = nil
                    self.currentMonitorTiles = []
                }
            }
            .store(in: &cancellables)
    }

    deinit {
        stopMainObserver()
        stopTileMatching()
        cancellables.forEach { $0.cancel() }
        overlayWindow?.close()
    }

    // MARK: - Private Methods

    // Initiates the main observer timer and starts the "main loop" monitoring for utility key + dragging
    private func startMainObserver() {
        // Ensure timer runs on the main run loop so it always fires
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            // Avoid creating multiple timers
            if self.observerTimer != nil { return }
            let timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                self?.mainObserver()
            }
            self.observerTimer = timer
            RunLoop.main.add(timer, forMode: .common)

            self.debugStore.addMessage(
                source: "WindowManager",
                message: "Started main observer",
                group: "Informal"
            )
        }
    }

    // Stops the main observer timer and clears the "main loop" monitoring
    private func stopMainObserver() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.observerTimer?.invalidate()
            self.observerTimer = nil

            self.debugStore.addMessage(
                source: "WindowManager",
                message: "Stopped main observer",
                group: "Informal"
            )
        }
    }

    // Handles the start of tile matching when utility key + dragging is detected (precondition based timer)
    private func startTileMatching() {
        // Ensure this timer runs on the main run loop
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.tileMatchTimer?.invalidate()
            let timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                self?.findMatchingTile()
            }
            self.tileMatchTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    // Stops the tile matching timer and clears the current matched tile
    private func stopTileMatching() {
        tileMatchTimer?.invalidate()
        tileMatchTimer = nil
        lastMatchedTileId = nil
        currentMatchedTile = nil
    }

    // Reactively updates the current monitor tiles based on the active profile and current monitor name
    private func updateCurrentMonitorTiles() {
        debugStore.addMessage(
            source: "WindowManager",
            message: "updateCurrentMonitorTiles called with active profile: \(activeProfile?.name ?? "nil")",
            group: "Debug"
        )

        guard let activeProfile = activeProfile else {
            currentMonitorTiles = []
            if currentMatchedTile != nil {
                currentMatchedTile = nil
                lastMatchedTileId = nil
                highlightMatchingTile(state: false)
            }
            return
        }

        let oldTiles = currentMonitorTiles

        // Find the monitor that matches current monitor name and get its tiles
        if let currentMonitor = activeProfile.monitors.first(where: { $0.device == state.currentMonitorName }) {
            // Store new tiles
            let newTiles = currentMonitor.tiles

            debugStore.addMessage(
                source: "WindowManager",
                message: """
                Updating tiles for monitor: \(currentMonitor.device)
                Current count: \(currentMonitorTiles.count)
                New count: \(newTiles.count)
                Tile IDs: \(newTiles.map { $0.id })
                """,
                group: "Debug"
            )

            // Update the tiles array
            currentMonitorTiles = newTiles

            // If tiles have changed, reset the highlighting
            if !areTilesEqual(oldTiles, currentMonitorTiles) {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Tiles changed - resetting highlight",
                    group: "Debug"
                )
                // Reset the highlight and matching state
                highlightMatchingTile(state: false)
                currentMatchedTile = nil
                lastMatchedTileId = nil

                // Force an immediate tile match check if preconditions are met
                if isPreconditionMet {
                    DispatchQueue.main.async { [weak self] in
                        self?.findMatchingTile()
                    }
                }
            }
        } else {
            currentMonitorTiles = []

            // Clear highlight when no tiles are available
            highlightMatchingTile(state: false)
            currentMatchedTile = nil
            lastMatchedTileId = nil

            debugStore.addMessage(
                source: "WindowManager",
                message: "No tiles found for monitor: \(state.currentMonitorName)",
                group: "Informal"
            )
        }
    }

    // Add new method to set up observation of tile changes
    private func setupTileObserver(for profile: Profile) {
        debugStore.addMessage(
            source: "WindowManager",
            message: "Setting up tile observer for profile: \(profile.name)",
            group: "Debug"
        )

        // Remove any existing tile observation publishers
        cancellables = cancellables.filter { !String(describing: $0).contains("tileObserver") }

        // Observe the profiles collection
        profileStore.$profiles
            .receive(on: DispatchQueue.main)
            .sink { [weak self] profiles in
                guard let self = self,
                      let updatedProfile = profiles.first(where: { $0.id == profile.id }),
                      let activeProfile = self.activeProfile,
                      updatedProfile.id == activeProfile.id else {
                    return
                }

                // Check if we need to update for the current monitor
                if let currentMonitor = updatedProfile.monitors.first(where: { $0.device == self.state.currentMonitorName }) {
                    let newTiles = currentMonitor.tiles

                    // Only update if tiles have changed
                    if !self.areTilesEqual(self.currentMonitorTiles, newTiles) {
                        self.debugStore.addMessage(
                            source: "WindowManager",
                            message: """
                            Tile change detected:
                            Current count: \(self.currentMonitorTiles.count)
                            New count: \(newTiles.count)
                            Current IDs: \(self.currentMonitorTiles.map { $0.id })
                            New IDs: \(newTiles.map { $0.id })
                            """,
                            group: "Debug"
                        )

                        // Update tiles
                        self.currentMonitorTiles = newTiles

                        // Reset highlighting state
                        self.highlightMatchingTile(state: false)
                        self.currentMatchedTile = nil
                        self.lastMatchedTileId = nil

                        // Force an immediate tile match check if preconditions are met
                        if self.isPreconditionMet {
                            self.findMatchingTile()
                        }
                    }
                }
            }
            .store(in: &cancellables)
    }

    // Helper method to compare tile collections
    private func areTilesEqual(_ tiles1: [Tile], _ tiles2: [Tile]) -> Bool {
        guard tiles1.count == tiles2.count else { return false }

        // Simple check - if any IDs are different, tiles are not equal
        let ids1 = Set(tiles1.map { $0.id })
        let ids2 = Set(tiles2.map { $0.id })

        return ids1 == ids2
    }

    // Tried to find a matching tile in the Profile based on the current cursor position
    private func findMatchingTile() {
        debugStore.addMessage(
            source: "WindowManager",
            message: "Finding matching tile among \(currentMonitorTiles.count) tiles",
            group: "Debug"
        )

        // If there's no active profile or we have no tiles, don't bother
        guard activeProfile != nil && !currentMonitorTiles.isEmpty else {
            if currentMatchedTile != nil {
                // Clear any existing highlight if we have no valid tiles
                lastMatchedTileId = nil
                currentMatchedTile = nil
                highlightMatchingTile(state: false)
            }
            return
        }

        let cursorPosition = EventTapManager.shared.getCurrentCursorPosition()
        let globalPoint = cursorPosition.cgPoint

        // Sort tiles by zIndex in descending order before finding a match
        let matchedTile = currentMonitorTiles
            .sorted(by: { $0.zIndex > $1.zIndex })
            .first { tile in
                let tileRect = CGRect(
                    x: tile.startX,
                    y: tile.startY,
                    width: tile.endX - tile.startX,
                    height: tile.endY - tile.startY
                )
                return tileRect.contains(globalPoint)
            }

        if let tile = matchedTile {
            if lastMatchedTileId != tile.id {
                // Only log when entering a new tile
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Entered tile: \(tile.id), bounds: (\(tile.startX),\(tile.startY)) - (\(tile.endX),\(tile.endY))",
                    group: "Debug"
                )

                lastMatchedTileId = tile.id
                currentMatchedTile = tile
                highlightMatchingTile(state: true, tile: tile)
            }
        } else if lastMatchedTileId != nil {
            // Only log when leaving a tile
            debugStore.addMessage(
                source: "WindowManager",
                message: "Left tile area at position \(globalPoint.x), \(globalPoint.y)",
                group: "Debug"
            )

            lastMatchedTileId = nil
            currentMatchedTile = nil
            highlightMatchingTile(state: false)
        }
    }

    // Highlights the matching tile with a semi-transparent overlay window
    private func highlightMatchingTile(state: Bool = true, tile: Tile? = nil) {
       DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            if (!state) {
                self.overlayWindow?.orderOut(nil)
                return
            }

            guard let tileToHighlight = tile ?? self.currentMatchedTile,
                  let activeProfile = self.activeProfile,
                  let currentMonitor = activeProfile.monitors.first(where: { $0.device == self.state.currentMonitorName }),
                  let screen = NSScreen.screens.first(where: { $0.localizedName == currentMonitor.device }) else {
                return
            }

            // Convert from global coordinates to screen-specific coordinates
            let overlayRect = NSRect(
                x: tileToHighlight.startX,  // Subtract monitor's X offset
                y: screen.frame.height - (tileToHighlight.endY - currentMonitor.frameY),  // Convert Y and subtract monitor's Y offset
                width: tileToHighlight.endX - tileToHighlight.startX,
                height: tileToHighlight.endY - tileToHighlight.startY
            )

            debugStore.addMessage(
                source: "WindowManager",
                message: """
                Highlight Coordinate Conversion:
                Global Tile: (\(tileToHighlight.startX), \(tileToHighlight.startY)) - (\(tileToHighlight.endX), \(tileToHighlight.endY))
                Monitor Offset: frameX: \(currentMonitor.frameX), frameY: \(currentMonitor.frameY)
                Screen Height: \(screen.frame.height)
                Final Overlay: origin(\(overlayRect.origin.x), \(overlayRect.origin.y)) size(\(overlayRect.size.width), \(overlayRect.size.height))
                """,
                group: "Debug"
            )

            if self.overlayWindow == nil {
                self.overlayWindow = self.createOverlayWindow(rect: overlayRect)
            } else {
                self.overlayWindow?.setFrame(overlayRect, display: true)
            }

            self.overlayWindow?.orderFront(nil)
        }
    }

    // Resizes the focused window using the Accessibility API
    private func resizeWindowUsingAxApi(applicationPID: String? = nil, coordinates: (x: Int, y: Int)? = nil, dimensions: (w: Int, h: Int)? = nil) {
        var app: NSRunningApplication

        // Get the specified application or fallback to frontmost application
        if let pidStr = applicationPID, let pid = pid_t(pidStr) {
            guard let foundApp = NSRunningApplication(processIdentifier: pid) else {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Error: Could not find application with PID \(pid)",
                    group: "Error"
                )
                return
            }
            app = foundApp
        } else {
            guard let frontmostApp = NSWorkspace.shared.frontmostApplication else {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Error: Could not get frontmost application",
                    group: "Error"
                )
                return
            }
            app = frontmostApp
        }

        debugStore.addMessage(
            source: "WindowManager",
            message: "Working with application: \(app.localizedName ?? "Unknown") (PID: \(app.processIdentifier))",
            group: "Debug"
        )

        // Get the AX API application object
        let axApp = AXUIElementCreateApplication(app.processIdentifier)

        // Get the focused window
        var axWindow: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &axWindow)
        guard error == .success, let window = axWindow else {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Error: Could not get focused window, error code: \(error.rawValue)",
                group: "Error"
            )

            return
        }

        // Check if the window is resizable
        var isResizable: DarwinBoolean = false
        let resizableError = AXUIElementIsAttributeSettable(window as! AXUIElement, kAXSizeAttribute as CFString, &isResizable)

        if resizableError != .success {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Error checking if window is resizable: \(resizableError.rawValue)",
                group: "Error"
            )
        }

        if !isResizable.boolValue {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Warning: Window: \(app.localizedName ?? "Unknown") (PID: \(app.processIdentifier)) does not appear to be resizable!",
                group: "Error"
            )
        }

        // Get original size and position for debugging
        var origPosValue: CFTypeRef?
        var origSizeValue: CFTypeRef?
        var origPosition = CGPoint.zero
        var origSize = CGSize.zero

        AXUIElementCopyAttributeValue(window as! AXUIElement, kAXPositionAttribute as CFString, &origPosValue)
        AXUIElementCopyAttributeValue(window as! AXUIElement, kAXSizeAttribute as CFString, &origSizeValue)

        if let origPosValue = origPosValue, let origSizeValue = origSizeValue {
            AXValueGetValue(origPosValue as! AXValue, .cgPoint, &origPosition)
            AXValueGetValue(origSizeValue as! AXValue, .cgSize, &origSize)
            debugStore.addMessage(
                source: "WindowManager",
                message: """
                Original window position: \(origPosition.x), \(origPosition.y)
                Original window size: \(origSize.width), \(origSize.height)
                """,
                group: "Debug"
            )
        }

        // Set size based on parameters
        var size = CGSize(width: CGFloat(dimensions?.w ?? 100), height: CGFloat(dimensions?.h ?? 100))
        let axSize = AXValueCreate(AXValueType.cgSize, &size)!

        // Set position based on parameters
        var position = CGPoint(x: CGFloat(coordinates?.x ?? 100), y: CGFloat(coordinates?.y ?? 100))
        let axPosition = AXValueCreate(AXValueType.cgPoint, &position)!

        // Try a more complete approach to ensure resize works
        debugStore.addMessage(
            source: "WindowManager",
            message: """
            Setting window size to \(size.width) x \(size.height)...
            """,
            group: "Debug"
        )
        let sizeResult = AXUIElementSetAttributeValue(window as! AXUIElement, kAXSizeAttribute as CFString, axSize)
        if sizeResult != .success {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Failed to set window size: \(sizeResult.rawValue)",
                group: "Error"
            )
        }

        debugStore.addMessage(
            source: "WindowManager",
            message: """
            Setting window position to (\(position.x), \(position.y))...
            """,
            group: "Debug"
        )
        let posResult = AXUIElementSetAttributeValue(window as! AXUIElement, kAXPositionAttribute as CFString, axPosition)
        if posResult != .success {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Failed to set window position: \(posResult.rawValue)",
                group: "Error"
            )
        }

        // reset the size and position values 3 times to ensure the window is resized
        for _ in 0..<3 {
            AXUIElementSetAttributeValue(window as! AXUIElement, kAXSizeAttribute as CFString, axSize)
            AXUIElementSetAttributeValue(window as! AXUIElement, kAXPositionAttribute as CFString, axPosition)
        }

        // After all the resize attempts, check if the window was actually resized
        var finalPosValue: CFTypeRef?
        var finalSizeValue: CFTypeRef?
        var finalPosition = CGPoint.zero
        var finalSize = CGSize.zero

        AXUIElementCopyAttributeValue(window as! AXUIElement, kAXPositionAttribute as CFString, &finalPosValue)
        AXUIElementCopyAttributeValue(window as! AXUIElement, kAXSizeAttribute as CFString, &finalSizeValue)

        if let finalPosValue = finalPosValue,
           let finalSizeValue = finalSizeValue {
            AXValueGetValue(finalPosValue as! AXValue, .cgPoint, &finalPosition)
            AXValueGetValue(finalSizeValue as! AXValue, .cgSize, &finalSize)

            // Check if the window was actually resized
            let targetSize = CGSize(width: CGFloat(dimensions?.w ?? 100), height: CGFloat(dimensions?.h ?? 100))
            let targetPosition = CGPoint(x: CGFloat(coordinates?.x ?? 100), y: CGFloat(coordinates?.y ?? 100))

            // Allow for small floating-point differences
            let sizeMatches = abs(finalSize.width - targetSize.width) < 1.0 && abs(finalSize.height - targetSize.height) < 1.0
            let positionMatches = abs(finalPosition.x - targetPosition.x) < 1.0 && abs(finalPosition.y - targetPosition.y) < 1.0

            if sizeMatches && positionMatches {
                // Window was successfully resized, cancel the utility key debounce
                EventTapManager.shared.cancelCurrentDebounce()

                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Window resize successful - cancelled utility key debounce",
                    group: "Debug"
                )
            }
        }
    }

    // Convenience method to calculate the window coordinates and dimensions based on a tile's dimensions
    private func maximizeWindowIntoTileSpace() {
        guard let tileToMaximize = currentMatchedTile else {
            return
        }

        // Calculate coordinates and dimensions similar to highlightMatchingTile
        let x = tileToMaximize.startX
        let y = tileToMaximize.startY
        let width = tileToMaximize.endX - tileToMaximize.startX
        let height = tileToMaximize.endY - tileToMaximize.startY

        debugStore.addMessage(
            source: "WindowManager",
            message: """
            Attempting to change window position and size to:
            Position: (\(x), \(y))
            Size: \(width) x \(height)
            """,
            group: "Debug"
        )

        resizeWindowUsingAxApi(
            coordinates: (x: Int(x), y: Int(y)),
            dimensions: (w: Int(width), h: Int(height))
        )
    }

    // Creates the NSWindow overlay for highlighting the matched tile
    private func createOverlayWindow(rect: NSRect) -> NSWindow {
        let window = NSWindow(
            contentRect: rect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        window.isOpaque = false
        window.hasShadow = false
        window.level = .floating
        window.ignoresMouseEvents = true
        window.backgroundColor = .clear
        window.collectionBehavior = [.stationary, .canJoinAllSpaces]

        // Create a simple view with accent color background
        let highlightView = NSView(frame: NSRect(origin: .zero, size: rect.size))
        highlightView.wantsLayer = true
        highlightView.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.33).cgColor
        highlightView.layer?.borderWidth = 2
        highlightView.layer?.borderColor = NSColor.controlAccentColor.cgColor
        highlightView.autoresizingMask = [.width, .height]

        window.contentView = highlightView
        return window
    }

    // Showing the available tiles from the ProfileEditorView as a transparent overlay
    private func showEditorViewAsTransparentOverlay() {
        guard let activeProfile = profileListController.profiles.first(where: { $0.isActive }) else { return }

        // Perform on main thread to ensure proper window handling
        DispatchQueue.main.async {
            ProfileEditorViewController.shared.showTransparentOverlay(profile: activeProfile, controller: self.profileListController)
        }
    }

    // Force close all ProfileEditorView windows and reset the state
    private func forceCloseAllProfileEditorViews() {
        DispatchQueue.main.async {
            // This will find and close any window containing a ProfileEditorView
            for window in NSApp.windows {
                // Check if the window has a view controller that's hosting a ProfileEditorView
                if window.contentViewController is NSHostingController<ProfileEditorView> {
                    window.close()
                }
                // Also check the content view for any hosting views containing ProfileEditorView
                else if let contentView = window.contentView {
                    let hasProfileEditorView = contentView.subviews.contains { subview in
                        String(describing: type(of: subview)).contains("ProfileEditorView")
                    }
                    if hasProfileEditorView {
                        window.close()
                    }
                }
            }

            // Reset state in the ProfileEditorViewController
            ProfileEditorViewController.shared.resetWindowState()
        }
    }

    // Refresh the highlight overlay if the matched tile still exists
    private func refreshHighlight() {
        if let currentTile = currentMatchedTile {
            // Check if the tile still exists in updated tiles
            if !currentMonitorTiles.contains(where: { $0.id == currentTile.id }) {
                // Tile was removed, clear highlight
                highlightMatchingTile(state: false)
                currentMatchedTile = nil
                lastMatchedTileId = nil
            } else if let updatedTile = currentMonitorTiles.first(where: { $0.id == currentTile.id }) {
                // Tile exists but might have changed, update highlight
                currentMatchedTile = updatedTile
                highlightMatchingTile(state: true, tile: updatedTile)
            }
        }
    }

    // MARK: - Main Observer
    // Main observer method that checks for utility key + dragging state changes
    private func mainObserver() {
        // If we don't have accessibility permission, ensure we clean up UI and skip work
        if !state.hasAccessibilityPerm {
            if isPreconditionMet {
                isPreconditionMet = false
                stopTileMatching()
                highlightMatchingTile(state: false)
            }
            return
        }
        // Only block if regular window is open (not overlay)
        if ProfileEditorViewController.isRegularWindowOpen {
            if isPreconditionMet {
                isPreconditionMet = false
                stopTileMatching()
                highlightMatchingTile(state: false)
            }
            lastDraggingState = state.isDragging  // Update last state
            return
        }

        // Check for dragging state change
        let draggingStateChanged = lastDraggingState != state.isDragging
        lastDraggingState = state.isDragging

        if state.isDragging && state.isUtilityKeyPressed {
            if isPreconditionMet == false {
                isPreconditionMet = true
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Preconditions are met",
                    group: "Informal"
                )
                startTileMatching()
                showEditorViewAsTransparentOverlay()
            }
        } else {
            if isPreconditionMet == true {
                // Force close all ProfileEditorView windows
                forceCloseAllProfileEditorViews()

                // Perform window resize if dragging just stopped and we have a matched tile
                if draggingStateChanged && !state.isDragging && currentMatchedTile != nil {
                    maximizeWindowIntoTileSpace()
                }

                // Hide any tile highlighting
                highlightMatchingTile(state: false)

                isPreconditionMet = false
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Preconditions not met",
                    group: "Informal"
                )

                stopTileMatching()
            } else if draggingStateChanged && !state.isDragging && currentMatchedTile != nil {
                // Handle case when utility key was released before dragging ended
                maximizeWindowIntoTileSpace()
                highlightMatchingTile(state: false)
                stopTileMatching()
            }
        }
    }

    // New method to handle profile changes in one place
    private func handleProfileChange(_ profile: Profile) {
        debugStore.addMessage(
            source: "WindowManager",
            message: "Profile change detected: \(profile.name)",
            group: "Debug"
        )

        // Reset tile matching state
        stopTileMatching()
        highlightMatchingTile(state: false)
        currentMatchedTile = nil
        lastMatchedTileId = nil

        // Set up the tile observer before updating tiles
        setupTileObserver(for: profile)

        // Update tiles for current monitor
        updateCurrentMonitorTiles()

        // Restart tile matching if conditions are met
        if isPreconditionMet {
            startTileMatching()
        }

          debugStore.addMessage(
            source: "WindowManager",
            message: "handleProfileChange: \(profile.name) with \(profile.monitors.count) monitors",
            group: "Debug"
        )
    }
}
