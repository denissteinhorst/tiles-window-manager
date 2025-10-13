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
    private var currentMatchedMonitorDevice: String? // Device name of monitor containing the matched tile
    private var overlayWindow: NSWindow?            // Highlight overlay window
    private var lastDraggingState: Bool = false     // Last dragging state
    private var currentProfileId: UUID?             // Track current profile ID to detect changes
    private var activeDraggingAXWindow: AXUIElement? // Cached AX window during an active drag
    private var lastExternalWindowPID: pid_t?        // Last successfully targeted non-self application PID
    private var wasDraggingSelfWindow: Bool = false  // Whether the current drag originated from our own (TilesWM) window
    private var electronStabilizers: [pid_t: DispatchWorkItem] = [:]
    private let electronStabilizerQueue = DispatchQueue(label: "com.tileswm.windowmanager.electron-stabilizer", qos: .userInitiated)
    private let electronStabilizerLock = NSLock()

    private struct WindowGeometryOutcome {
        let finalPosition: CGPoint?
        let finalSize: CGSize?
        let sizeMatches: Bool
        let positionMatches: Bool
        let attempts: Int
    }

    // Determine the frontmost external application's PID by inspecting on-screen window list (z-ordered)
    private func frontmostExternalPID() -> pid_t? {
        let selfPid = ProcessInfo.processInfo.processIdentifier
        guard let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        for entry in windowList { // Already front-to-back order
            guard let layer = entry[kCGWindowLayer as String] as? Int, layer == 0 else { continue } // Only normal windows
            guard let pid = entry[kCGWindowOwnerPID as String] as? pid_t else { continue }
            if pid == selfPid { continue }
            // Optionally ignore transparent / zero-sized windows
            if let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
               let w = boundsDict["Width"] as? CGFloat,
               let h = boundsDict["Height"] as? CGFloat,
               (w < 40 || h < 40) { // Skip tiny utility windows
                continue
            }
            return pid
        }
        return nil
    }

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

        // Immediately set up tile observation and current tiles for the active profile
        // so changes (like newly created tiles) take effect without restarting
        if let initialProfile = activeProfile {
            handleProfileChange(initialProfile)
        }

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

        // ALSO observe full profiles array so property edits (like tileOverlayOpacity) on the active profile
        // are reflected in real-time. Previously, only changing the active profile triggered an update, so
        // adjustments to the highlight opacity slider did not propagate to the cached activeProfile here.
        profileStore.$profiles
            .receive(on: DispatchQueue.main)
            .sink { [weak self] profiles in
                guard let self = self, let currentId = self.currentProfileId else { return }
                if let updated = profiles.first(where: { $0.id == currentId }), updated != self.activeProfile {
                    self.activeProfile = updated
                    // If an overlay highlight window is currently visible, refresh its appearance immediately.
                    self.updateOverlayWindowAppearance()
                }
            }
            .store(in: &cancellables)

        // React to accent color changes so overlay highlight updates instantly
        ColorStore.shared.$accentNSColor
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateOverlayWindowAppearance()
            }
            .store(in: &cancellables)
    }

    deinit {
        stopMainObserver()
        stopTileMatching()
        cancellables.forEach { $0.cancel() }
        overlayWindow?.close()
    electronStabilizerLock.lock()
    let pendingStabilizers = Array(electronStabilizers.values)
    electronStabilizers.removeAll()
    electronStabilizerLock.unlock()
    pendingStabilizers.forEach { $0.cancel() }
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

    private func cancelElectronStabilizer(for pid: pid_t) {
        electronStabilizerLock.lock()
        if let existing = electronStabilizers[pid] {
            existing.cancel()
            electronStabilizers.removeValue(forKey: pid)
        }
        electronStabilizerLock.unlock()
    }

    private func registerElectronStabilizer(_ workItem: DispatchWorkItem, for pid: pid_t) {
        electronStabilizerLock.lock()
        electronStabilizers[pid] = workItem
        electronStabilizerLock.unlock()
    }

    private func clearElectronStabilizer(for pid: pid_t, workItem: DispatchWorkItem) {
        electronStabilizerLock.lock()
        if let current = electronStabilizers[pid], current === workItem {
            electronStabilizers.removeValue(forKey: pid)
        }
        electronStabilizerLock.unlock()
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
        currentMatchedMonitorDevice = nil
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
                currentMatchedMonitorDevice = nil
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
                currentMatchedMonitorDevice = nil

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
            currentMatchedMonitorDevice = nil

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

        // First check ID set (fast path)
        let ids1 = Set(tiles1.map { $0.id })
        let ids2 = Set(tiles2.map { $0.id })
        guard ids1 == ids2 else { return false }

        // Sort deterministically by id to compare full tile data
        let sorted1 = tiles1.sorted { $0.id.uuidString < $1.id.uuidString }
        let sorted2 = tiles2.sorted { $0.id.uuidString < $1.id.uuidString }

        for (a, b) in zip(sorted1, sorted2) {
            if a != b { // Tile is Equatable so this checks geometry + zIndex + size
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Tile changed detected for id: \(a.id). Old: (\(a.startX),\(a.startY),\(a.endX),\(a.endY)) z:\(a.zIndex) -> New: (\(b.startX),\(b.startY),\(b.endX),\(b.endY)) z:\(b.zIndex)",
                    group: "Debug"
                )
                return false
            }
        }
        return true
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
                currentMatchedMonitorDevice = nil
                highlightMatchingTile(state: false)
            }
            return
        }

        let cursorPosition = EventTapManager.shared.getCurrentCursorPosition()
        let globalPoint = cursorPosition.cgPoint
        // Convert cursor to monitor-local for matching (top-left to top-left)
        var localPoint = globalPoint
        if let activeProfile = activeProfile,
           let currentMonitor = activeProfile.monitors.first(where: { $0.device == state.currentMonitorName }),
           let monitorID = MonitorManager.shared.displayID(forName: currentMonitor.device),
           let runtimeMonitor = MonitorManager.shared.monitor(withID: monitorID) {
            localPoint = runtimeMonitor.globalToLocal(globalPoint)
        } else if let activeProfile = activeProfile,
                  let currentMonitor = activeProfile.monitors.first(where: { $0.device == state.currentMonitorName }) {
            // Fallback approximation using stored frame offsets (top-left to top-left)
            localPoint = CGPoint(x: globalPoint.x - currentMonitor.frameX,
                                 y: globalPoint.y - currentMonitor.frameY)
        }

        // Use shared utility so editor + runtime share identical prioritization semantics
        let matchedTile = TileUtils.findMatchingTile(
            cursorPosition: localPoint,
            tiles: currentMonitorTiles,
            previousHighlightedId: lastMatchedTileId,
            hysteresis: 8,      // Slightly larger in runtime for smoother movement
            softEdge: 6         // Match editor behaviour for edge forgiveness
        )

        if let tile = matchedTile {
            if lastMatchedTileId != tile.id {
                // Only log when entering a new tile
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Entered tile: \(tile.id), bounds: (\(tile.startX),\(tile.startY)) - (\(tile.endX),\(tile.endY)) z:\(tile.zIndex)",
                    group: "Debug"
                )

                lastMatchedTileId = tile.id
                currentMatchedTile = tile
                currentMatchedMonitorDevice = self.state.currentMonitorName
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
            currentMatchedMonitorDevice = nil
            highlightMatchingTile(state: false)
        }
    }

    // Highlights the matching tile with a semi-transparent overlay window
    private func highlightMatchingTile(state: Bool = true, tile: Tile? = nil) {
       DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            if (!state) {
                self.overlayWindow?.orderOut(nil)
                self.currentMatchedMonitorDevice = nil
                return
            }

            guard let tileToHighlight = tile ?? self.currentMatchedTile,
                  let activeProfile = self.activeProfile else {
                return
            }

            let monitorDevice = self.currentMatchedMonitorDevice ?? self.state.currentMonitorName
            guard let currentMonitor = activeProfile.monitors.first(where: { $0.device == monitorDevice }) else {
                return
            }
            self.currentMatchedMonitorDevice = currentMonitor.device

            // Compute overlay rect using AppKit's bottom-left coordinates to match EditorView's highlight.
            let overlayRect: NSRect = TileUtils.calculateOverlayRectAppKit(for: tileToHighlight, on: currentMonitor, padding: 0)

            debugStore.addMessage(
                source: "WindowManager",
                message: "Overlay rect for tile on monitor \(currentMonitor.device): origin(\(overlayRect.origin.x),\(overlayRect.origin.y)) size(\(overlayRect.width)x\(overlayRect.height))",
                group: "Debug"
            )

            if self.overlayWindow == nil {
                self.overlayWindow = self.createOverlayWindow(rect: overlayRect)
            } else {
                self.overlayWindow?.setFrame(overlayRect, display: true)
                // Update opacity mapping on every refresh to avoid stale visual state
                if let highlightView = self.overlayWindow?.contentView, let layer = highlightView.layer, let profile = self.activeProfile {
                    let slider = min(max(profile.tileOverlayOpacity, 0.0), 1.0)
                    let backgroundAlpha = 0.075 + (1.0 - 0.075) * slider
                    let strokeAlphaHighlighted = 0.10 + (1.0 - 0.10) * slider
                    let accent = ColorStore.shared.accentNSColor
                    layer.backgroundColor = accent.withAlphaComponent(backgroundAlpha).cgColor
                    layer.borderColor = accent.withAlphaComponent(strokeAlphaHighlighted).cgColor
                }
            }

            self.overlayWindow?.orderFront(nil)
        }
    }

    private func windowElementSupportsGeometry(_ element: AXUIElement) -> Bool {
        var positionRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        let positionResult = AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionRef)
        let sizeResult = AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef)

        var isSettable = DarwinBoolean(false)
        let positionSettable = AXUIElementIsAttributeSettable(element, kAXPositionAttribute as CFString, &isSettable) == .success && isSettable.boolValue
        isSettable = false
        let sizeSettable = AXUIElementIsAttributeSettable(element, kAXSizeAttribute as CFString, &isSettable) == .success && isSettable.boolValue

        let positionSupported = positionResult == .success || positionSettable
        let sizeSupported = sizeResult == .success || sizeSettable

        return positionSupported && sizeSupported
    }

    private func canonicalWindowElement(_ candidate: AXUIElement,
                                        for app: NSRunningApplication,
                                        depth: Int = 0) -> AXUIElement? {
        if depth > 8 { return nil }

        var pid: pid_t = 0
        AXUIElementGetPid(candidate, &pid)
        if pid != 0 && pid != app.processIdentifier {
            return nil
        }

        if windowElementSupportsGeometry(candidate) {
            return candidate
        }

        var roleRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(candidate, kAXRoleAttribute as CFString, &roleRef) == .success,
           let role = roleRef as? String,
           role == (kAXWindowRole as String) {
            return candidate
        }

        var childrenRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(candidate, kAXChildrenAttribute as CFString, &childrenRef) == .success,
           let children = childrenRef as? [AXUIElement] {
            for child in children {
                if let window = canonicalWindowElement(child, for: app, depth: depth + 1) {
                    return window
                }
            }
        }

        return nil
    }

    private func resolveWindowElement(for app: NSRunningApplication,
                                      hintedElement: AXUIElement? = nil) -> AXUIElement? {
        let axApp = AXUIElementCreateApplication(app.processIdentifier)

        func sanitize(_ element: AXUIElement?) -> AXUIElement? {
            guard let element else { return nil }
            return canonicalWindowElement(element, for: app)
        }

        func attributeValue(_ attribute: CFString) -> AXUIElement? {
            var lastError: AXError = .success
            for attempt in 0..<5 {
                var value: CFTypeRef?
                let result = AXUIElementCopyAttributeValue(axApp, attribute, &value)
                lastError = result
                if result == .success, let value,
                   CFGetTypeID(value) == AXUIElementGetTypeID() {
                    let element = value as! AXUIElement
                    return element
                }
                if result == .cannotComplete {
                    usleep(40_000)
                } else if attempt < 4 {
                    usleep(20_000)
                }
            }
            if lastError != .success && lastError != .cannotComplete && globalStore.global.isAdvancedDebugEnabled {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "resolveWindowElement attribute \(attribute) failed with error \(lastError.rawValue)",
                    group: "Debug"
                )
            }
            return nil
        }

        if let hinted = sanitize(hintedElement) {
            return hinted
        }

        let priorityAttributes: [CFString] = [
            kAXFocusedWindowAttribute as CFString,
            kAXMainWindowAttribute as CFString
        ]

        for attribute in priorityAttributes {
            if let candidate = attributeValue(attribute),
               let sanitized = sanitize(candidate) {
                return sanitized
            }
        }

        var windowsRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef) == .success,
           let windows = windowsRef as? [AXUIElement] {
            for candidate in windows {
                if let sanitized = sanitize(candidate) {
                    return sanitized
                }
            }
        }

        return nil
    }

    // Resizes the focused window using the Accessibility API
    private func resizeWindowUsingAxApi(applicationPID: String? = nil, windowElement: AXUIElement? = nil, coordinates: (x: Int, y: Int)? = nil, dimensions: (w: Int, h: Int)? = nil) {
        // Guard for accessibility permission (sandbox can transiently claim no permission for a split second after prompt acceptance)
        guard AXIsProcessTrusted() else {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Abort resize: accessibility not trusted at call time",
                group: "Error"
            )
            return
        }

        // Helper to resolve app + focused window robustly (with fallback + retries)
        struct AXResolvedWindow {
            let app: NSRunningApplication
            let window: AXUIElement
        }

        func resolveFocusedWindow(pidOverride: pid_t?, preferredWindow: AXUIElement?) -> AXResolvedWindow? {
            var candidates: [NSRunningApplication] = []
            var seenPids = Set<pid_t>()

            if let pid = pidOverride,
               let explicit = NSRunningApplication(processIdentifier: pid),
               seenPids.insert(explicit.processIdentifier).inserted {
                candidates.append(explicit)
            }

            let systemWide = AXUIElementCreateSystemWide()
            var focusedAppRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(systemWide, kAXFocusedApplicationAttribute as CFString, &focusedAppRef) == .success,
               let focusedAppRef,
               CFGetTypeID(focusedAppRef) == AXUIElementGetTypeID() {
                var focusedPid: pid_t = 0
                AXUIElementGetPid(focusedAppRef as! AXUIElement, &focusedPid)
                if let focused = NSRunningApplication(processIdentifier: focusedPid),
                   seenPids.insert(focusedPid).inserted {
                    candidates.append(focused)
                }
            }

            if let frontmost = NSWorkspace.shared.frontmostApplication,
               seenPids.insert(frontmost.processIdentifier).inserted {
                candidates.append(frontmost)
            }

            for app in candidates {
                let hint: AXUIElement? = {
                    guard let preferredWindow else { return nil }
                    var pid: pid_t = 0
                    AXUIElementGetPid(preferredWindow, &pid)
                    return (pid == 0 || pid == app.processIdentifier) ? preferredWindow : nil
                }()

                if let window = resolveWindowElement(for: app, hintedElement: hint) ?? resolveWindowElement(for: app) {
                    return AXResolvedWindow(app: app, window: window)
                }
            }

            if globalStore.global.isAdvancedDebugEnabled {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "resolveFocusedWindow failed for provided candidates",
                    group: "Informal"
                )
            }
            return nil
        }

        // Attempt resolution (if we just ended drag the window may still be moving; small delay can help)
        // Introduce a tiny deferred run if mouse just released (<50ms ago) could be implemented later; for now immediate.
        let pidParam: pid_t? = applicationPID.flatMap { pid_t($0) }
        let resolved: (app: NSRunningApplication, window: AXUIElement)? = {
            if let w = windowElement {
                var pid: pid_t = 0
                AXUIElementGetPid(w, &pid)
                if let app = NSRunningApplication(processIdentifier: pid) {
                    if let target = resolveWindowElement(for: app, hintedElement: w) ?? resolveWindowElement(for: app) {
                        return (app, target)
                    }
                }
            }
            if let r = resolveFocusedWindow(pidOverride: pidParam, preferredWindow: windowElement) { return (r.app, r.window) }
            return nil
        }()

        guard let resolvedPair = resolved else {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Abort resize: no target window captured.",
                group: "Error"
            )
            return
        }
        let app = resolvedPair.app
        let window = resolvedPair.window

        // If we accidentally captured our own app window, attempt a deterministic fallback sequence
        if let bundleID = Bundle.main.bundleIdentifier, app.bundleIdentifier == bundleID {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Captured self window unexpectedly. Initiating fallback selection (CGWindow + history).",
                group: "Informal"
            )
            // Do not proceed if the drag originated from our own window — never resize other apps in that case
            if wasDraggingSelfWindow {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Abort resize: TilesWM window involved; not falling back to any other app.",
                    group: "Error"
                )
                return
            }

            func windowForApp(_ candidate: NSRunningApplication) -> AXUIElement? {
                resolveWindowElement(for: candidate)
            }

            // Priority 0: GlobalStore activeWindowPid (if present, external, and different from self)
            if let activePidStr = globalStore.global.activeWindowPid,
               let activePid = pid_t(activePidStr), activePid > 0,
               let activeApp = NSRunningApplication(processIdentifier: activePid),
               activeApp.bundleIdentifier != bundleID,
               let activeWin = windowForApp(activeApp) {
                lastExternalWindowPID = activePid
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Fallback (GlobalStore.activeWindowPid) -> \(activeApp.localizedName ?? "Unknown") PID=\(activePid)",
                    group: "Informal"
                )
                return resizeWindowUsingAxApi(applicationPID: String(activePid), windowElement: activeWin, coordinates: coordinates, dimensions: dimensions)
            }

            // Priority 1: previously remembered PID (if still valid)
            if let lastPid = lastExternalWindowPID,
               let remembered = NSRunningApplication(processIdentifier: lastPid),
               remembered.bundleIdentifier != bundleID,
               let rememberedWin = windowForApp(remembered) {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Fallback (remembered PID) -> \(remembered.localizedName ?? "Unknown") PID=\(remembered.processIdentifier)",
                    group: "Informal"
                )
                return resizeWindowUsingAxApi(applicationPID: String(remembered.processIdentifier), windowElement: rememberedWin, coordinates: coordinates, dimensions: dimensions)
            }

            // Priority 2: CGWindowList z-order (most reliable visual frontmost)
            if let cgPid = frontmostExternalPID(),
               let cgApp = NSRunningApplication(processIdentifier: cgPid),
               let cgWin = windowForApp(cgApp) {
                lastExternalWindowPID = cgPid
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Fallback (CGWindowList) -> \(cgApp.localizedName ?? "Unknown") PID=\(cgPid)",
                    group: "Informal"
                )
                return resizeWindowUsingAxApi(applicationPID: String(cgPid), windowElement: cgWin, coordinates: coordinates, dimensions: dimensions)
            }

            // Priority 3: any active non-self regular app
            let activeNonSelf = NSWorkspace.shared.runningApplications
                .filter { $0.isActive && $0.bundleIdentifier != bundleID }
                .sorted { $0.activationPolicy.rawValue < $1.activationPolicy.rawValue }
            for candidate in activeNonSelf {
                if let altWindow = windowForApp(candidate) {
                    lastExternalWindowPID = candidate.processIdentifier
                    debugStore.addMessage(
                        source: "WindowManager",
                        message: "Fallback (active list) -> \(candidate.localizedName ?? "Unknown") PID=\(candidate.processIdentifier)",
                        group: "Informal"
                    )
                    return resizeWindowUsingAxApi(applicationPID: String(candidate.processIdentifier), windowElement: altWindow, coordinates: coordinates, dimensions: dimensions)
                }
            }

            debugStore.addMessage(
                source: "WindowManager",
                message: "Fallback failed to identify external window. Aborting resize.",
                group: "Error"
            )
            return
        }

        // Update last external PID when we are resizing a non-self app window
        if let bundleID = Bundle.main.bundleIdentifier, app.bundleIdentifier != bundleID {
            lastExternalWindowPID = app.processIdentifier
        }

        // Ensure the application is active so accessibility writes target the intended window.
        if !app.isActive {
            let activateApp = {
                _ = app.activate(options: [])
            }
            if Thread.isMainThread {
                activateApp()
            } else {
                DispatchQueue.main.sync(execute: activateApp)
            }
            // Give macOS a short moment to bring the app forward before issuing geometry commands.
            usleep(40_000)
        }

        // Retrieve window title for debug clarity
        var titleRef: CFTypeRef?
        var windowTitle: String = app.localizedName ?? "Unknown"
        if AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &titleRef) == .success, let t = titleRef as? String, !t.isEmpty {
            windowTitle = t
        }

        // Prefer app.localizedName; if empty, fall back to windowTitle; else "Unknown"
        let appDisplayName: String = {
            if let name = app.localizedName, !name.isEmpty { return name }
            if !windowTitle.isEmpty { return windowTitle }
            return "Unknown"
        }()

        debugStore.addMessage(
            source: "WindowManager",
            message: "Working with application: \(app.localizedName ?? "Unknown") (PID: \(app.processIdentifier)) windowTitle=\(windowTitle)",
            group: "Debug"
        )

        // Check if the window is resizable
        var isResizable: DarwinBoolean = false
        let resizableError = AXUIElementIsAttributeSettable(window, kAXSizeAttribute as CFString, &isResizable)

        if resizableError != .success {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Error checking if window is resizable: \(resizableError.rawValue)",
                group: "Error"
            )
        }

        if !isResizable.boolValue {
            // Some apps report non-settable but still accept size/position; attempt a probe write of existing size
            var probeSizeRef: CFTypeRef?
            AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &probeSizeRef)
            if let probeSizeRef, CFGetTypeID(probeSizeRef) == AXValueGetTypeID() {
                var probeSize = CGSize.zero
                AXValueGetValue(probeSizeRef as! AXValue, .cgSize, &probeSize)
                let probeValue = AXValueCreate(.cgSize, &probeSize)!
                let probeResult = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, probeValue)
                if probeResult == .success {
                    debugStore.addMessage(
                        source: "WindowManager",
                        message: "Window reported not resizable via attribute-settable check, but probe succeeded. Proceeding.",
                        group: "Informal"
                    )
                } else {
                    debugStore.addMessage(
                        source: "WindowManager",
                        message: "Skipped resize because window not resizable — app=\(appDisplayName)",
                        group: "Error"
                    )
                    return
                }
            }
        }

        // Get original size and position for debugging
        var origPosValue: CFTypeRef?
        var origSizeValue: CFTypeRef?
        var origPosition = CGPoint.zero
        var origSize = CGSize.zero

        AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &origPosValue)
        AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &origSizeValue)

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

        let targetSize = CGSize(width: CGFloat(dimensions?.w ?? 100), height: CGFloat(dimensions?.h ?? 100))
        let targetPosition = CGPoint(x: CGFloat(coordinates?.x ?? 100), y: CGFloat(coordinates?.y ?? 100))

        debugStore.addMessage(
            source: "WindowManager",
            message: """
            Setting window size to \(targetSize.width) x \(targetSize.height)...
            """,
            group: "Debug"
        )

        debugStore.addMessage(
            source: "WindowManager",
            message: """
            Setting window position to (\(targetPosition.x), \(targetPosition.y))...
            """,
            group: "Debug"
        )

        let outcome = enforceWindowGeometry(
            on: window,
            targetPosition: targetPosition,
            targetSize: targetSize,
            app: app,
            appDisplayName: appDisplayName
        )

        if outcome.sizeMatches && outcome.positionMatches {
            EventTapManager.shared.cancelCurrentDebounce()

            if outcome.attempts > 1 {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Window resize completed after \(outcome.attempts) attempts for \(appDisplayName)",
                    group: "Informal"
                )
            }

            debugStore.addMessage(
                source: "WindowManager",
                message: "Window resize successful - cancelled utility key debounce",
                group: "Debug"
            )
        } else {
            if outcome.attempts > 1 {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Resize attempts exhausted (\(outcome.attempts)) for \(appDisplayName)",
                    group: "Informal"
                )
            }

            if let finalSize = outcome.finalSize, let finalPosition = outcome.finalPosition {
                let targetWidth = targetSize.width
                let targetHeight = targetSize.height
                let targetX = targetPosition.x
                let targetY = targetPosition.y
                let eps: CGFloat = 1.0
                let widthMatches = abs(finalSize.width - targetWidth) < eps
                let heightMatches = abs(finalSize.height - targetHeight) < eps
                let xMatches = abs(finalPosition.x - targetX) < eps
                let yMatches = abs(finalPosition.y - targetY) < eps

                if !widthMatches || !heightMatches {
                    var constraints: [String] = []
                    if !widthMatches {
                        if finalSize.width < targetWidth {
                            constraints.append("can't be wider than \(finalSize.width)")
                        } else {
                            constraints.append("can't be narrower than \(finalSize.width)")
                        }
                    }
                    if !heightMatches {
                        if finalSize.height < targetHeight {
                            constraints.append("can't be higher than \(finalSize.height)")
                        } else {
                            constraints.append("can't be lower than \(finalSize.height)")
                        }
                    }
                    if !constraints.isEmpty {
                        debugStore.addMessage(
                            source: "WindowManager",
                            message: "Detected partial resize: App=\(appDisplayName) \(constraints.joined(separator: " and "))",
                            group: "Error"
                        )
                    }
                }

                if (widthMatches && heightMatches) && (!xMatches || !yMatches) {
                    var posParts: [String] = []
                    if !xMatches { posParts.append("x -> \(finalPosition.x) (wanted \(targetX))") }
                    if !yMatches { posParts.append("y -> \(finalPosition.y) (wanted \(targetY))") }
                    let posText = posParts.joined(separator: ", ")
                    debugStore.addMessage(
                        source: "WindowManager",
                        message: "Detected partial move: App=\(appDisplayName) position limited (\(posText))",
                        group: "Error"
                    )
                }
            } else {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Unable to verify final geometry for \(appDisplayName) after \(outcome.attempts) attempts",
                    group: "Error"
                )
            }
        }
    }

    // Detects if an app is Electron-based by checking bundle identifier patterns and executable name
    private func isElectronApp(_ app: NSRunningApplication) -> Bool {
        // Check bundle identifier patterns common to Electron apps
        if let bundleID = app.bundleIdentifier {
            let electronPatterns = [
                "com.microsoft.VSCode",
                "com.tinyspeck.slackmacgap",
                "com.hnc.Discord",
                "com.electron.",
                ".electron.",
                "com.github.",
                "com.spotify.client"
            ]
            for pattern in electronPatterns {
                if bundleID.contains(pattern) {
                    return true
                }
            }
        }

        // Check if the executable path contains "Electron" or "Frameworks/Electron Framework"
        if let executableURL = app.executableURL {
            let path = executableURL.path
            if path.contains("Electron") || path.contains("Frameworks/Electron Framework") {
                return true
            }
        }

        return false
    }

    private func enforceWindowGeometry(on window: AXUIElement,
                                       targetPosition: CGPoint,
                                       targetSize: CGSize,
                                       app: NSRunningApplication,
                                       appDisplayName: String) -> WindowGeometryOutcome {
        let isElectron = isElectronApp(app)
        let pid = app.processIdentifier
        if isElectron {
            cancelElectronStabilizer(for: pid)
        }

        var workingWindow = resolveWindowElement(for: app, hintedElement: window) ?? window

        // Electron apps need more attempts but NO initial delay (apply immediately!)
        let maxAttempts = isElectron ? 12 : 6
        let epsilon: CGFloat = isElectron ? 0.75 : 1.0
        var attemptsUsed = 0
        var finalPosition: CGPoint?
        var finalSize: CGSize?
        var sizeMatches = false
        var positionMatches = false

        if isElectron {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Detected Electron app: \(appDisplayName) - using enhanced retry logic",
                group: "Debug"
            )
        }

        // Raise window immediately (no delays)
        let raiseError = AXUIElementPerformAction(workingWindow, kAXRaiseAction as CFString)
        if raiseError == .success {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Performed kAXRaiseAction for \(appDisplayName)",
                group: "Debug"
            )
        } else if raiseError != .notImplemented {
            debugStore.addMessage(
                source: "WindowManager",
                message: "kAXRaiseAction returned \(raiseError.rawValue) for \(appDisplayName)",
                group: "Informal"
            )
        }

        for attempt in 1...maxAttempts {
            attemptsUsed = attempt

            // Re-raise on retries only (not first attempt - that would delay initial resize)
            if isElectron && attempt > 1 {
                if let refreshed = resolveWindowElement(for: app, hintedElement: workingWindow) {
                    workingWindow = refreshed
                }
                _ = AXUIElementPerformAction(workingWindow, kAXRaiseAction as CFString)
            }

            if let refreshed = resolveWindowElement(for: app, hintedElement: workingWindow) {
                workingWindow = refreshed
            }

            var posValue = targetPosition
            var sizeValue = targetSize
            var writeFailed = false

            // For Electron: size-first is more reliable
            // For native: alternate approach
            let setSizeFirst = isElectron ? true : (attempt % 2 == 1)

            // IMMEDIATE application - no pre-delays
            if setSizeFirst {
                if let axSize = AXValueCreate(.cgSize, &sizeValue) {
                    let result = AXUIElementSetAttributeValue(workingWindow, kAXSizeAttribute as CFString, axSize)
                    writeFailed = writeFailed || (result != .success && result != .noValue)
                }
                if let axPosition = AXValueCreate(.cgPoint, &posValue) {
                    let result = AXUIElementSetAttributeValue(workingWindow, kAXPositionAttribute as CFString, axPosition)
                    writeFailed = writeFailed || (result != .success && result != .noValue)
                }
            } else {
                if let axPosition = AXValueCreate(.cgPoint, &posValue) {
                    let result = AXUIElementSetAttributeValue(workingWindow, kAXPositionAttribute as CFString, axPosition)
                    writeFailed = writeFailed || (result != .success && result != .noValue)
                }
                if let axSize = AXValueCreate(.cgSize, &sizeValue) {
                    let result = AXUIElementSetAttributeValue(workingWindow, kAXSizeAttribute as CFString, axSize)
                    writeFailed = writeFailed || (result != .success && result != .noValue)
                }
            }

            // For Electron: immediate reaffirmation (no delay before)
            // This fights compositor without waiting
            if isElectron || attempt >= 2 {
                var reaffirmSize = targetSize
                var reaffirmPos = targetPosition

                if let axSize = AXValueCreate(.cgSize, &reaffirmSize) {
                    let result = AXUIElementSetAttributeValue(workingWindow, kAXSizeAttribute as CFString, axSize)
                    writeFailed = writeFailed || (result != .success && result != .noValue)
                }
                if let axPosition = AXValueCreate(.cgPoint, &reaffirmPos) {
                    let result = AXUIElementSetAttributeValue(workingWindow, kAXPositionAttribute as CFString, axPosition)
                    writeFailed = writeFailed || (result != .success && result != .noValue)
                }
            }

            if writeFailed {
                if globalStore.global.isAdvancedDebugEnabled {
                    debugStore.addMessage(
                        source: "WindowManager",
                        message: "AX write failed for \(appDisplayName) on attempt \(attempt); retrying",
                        group: "Debug"
                    )
                }
                if let refreshed = resolveWindowElement(for: app, hintedElement: workingWindow) {
                    workingWindow = refreshed
                }
                usleep(isElectron ? 60_000 : 30_000)
                continue
            }

            // Minimal verification delays - just enough to read back values
            let delay: useconds_t = {
                if isElectron {
                    // Aggressive timing: 25ms first attempts, 60ms for retries
                    return attempt <= 3 ? 25_000 : 60_000
                } else {
                    // Native apps stay fast
                    return attempt <= 2 ? 20_000 : 40_000
                }
            }()
            usleep(delay)

            var posRef: CFTypeRef?
            var sizeRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(workingWindow, kAXPositionAttribute as CFString, &posRef) == .success,
               let posRef,
               CFGetTypeID(posRef) == AXValueGetTypeID() {
                var extracted = CGPoint.zero
                AXValueGetValue(posRef as! AXValue, .cgPoint, &extracted)
                finalPosition = extracted
            }

            if AXUIElementCopyAttributeValue(workingWindow, kAXSizeAttribute as CFString, &sizeRef) == .success,
               let sizeRef,
               CFGetTypeID(sizeRef) == AXValueGetTypeID() {
                var extracted = CGSize.zero
                AXValueGetValue(sizeRef as! AXValue, .cgSize, &extracted)
                finalSize = extracted
            }

            if let finalSize {
                sizeMatches = abs(finalSize.width - targetSize.width) < epsilon &&
                              abs(finalSize.height - targetSize.height) < epsilon
            } else {
                sizeMatches = false
            }

            if let finalPosition {
                positionMatches = abs(finalPosition.x - targetPosition.x) < epsilon &&
                                  abs(finalPosition.y - targetPosition.y) < epsilon
            } else {
                positionMatches = false
            }

            if sizeMatches && positionMatches {
                // For Electron apps: quick double-check then background stabilization
                if isElectron {
                    // Single fast verification (40ms)
                    usleep(40_000)

                    var verifyPosRef: CFTypeRef?
                    var verifySizeRef: CFTypeRef?
                    var verifyPos = CGPoint.zero
                    var verifySize = CGSize.zero

                    if AXUIElementCopyAttributeValue(workingWindow, kAXPositionAttribute as CFString, &verifyPosRef) == .success,
                       let verifyPosRef, CFGetTypeID(verifyPosRef) == AXValueGetTypeID() {
                        AXValueGetValue(verifyPosRef as! AXValue, .cgPoint, &verifyPos)
                    }

                    if AXUIElementCopyAttributeValue(workingWindow, kAXSizeAttribute as CFString, &verifySizeRef) == .success,
                       let verifySizeRef, CFGetTypeID(verifySizeRef) == AXValueGetTypeID() {
                        AXValueGetValue(verifySizeRef as! AXValue, .cgSize, &verifySize)
                    }

                    let verifyPosMatches = abs(verifyPos.x - targetPosition.x) < epsilon &&
                                          abs(verifyPos.y - targetPosition.y) < epsilon
                    let verifySizeMatches = abs(verifySize.width - targetSize.width) < epsilon &&
                                           abs(verifySize.height - targetSize.height) < epsilon

                    if !verifyPosMatches || !verifySizeMatches {
                        // Immediate correction without waiting
                        if !verifySizeMatches {
                            var correctSize = targetSize
                            if let axSize = AXValueCreate(.cgSize, &correctSize) {
                                _ = AXUIElementSetAttributeValue(workingWindow, kAXSizeAttribute as CFString, axSize)
                            }
                        }
                        if !verifyPosMatches {
                            var correctPos = targetPosition
                            if let axPosition = AXValueCreate(.cgPoint, &correctPos) {
                                _ = AXUIElementSetAttributeValue(workingWindow, kAXPositionAttribute as CFString, axPosition)
                            }
                        }

                        // Only retry if we haven't exhausted attempts
                        if attempt < maxAttempts {
                            debugStore.addMessage(
                                source: "WindowManager",
                                message: "Quick verification failed - correcting (attempt \(attempt))",
                                group: "Informal"
                            )
                            continue
                        }
                    }

                    // Launch background stabilization (async - doesn't block return)
                    if attempt <= 3 {
                        var workItem: DispatchWorkItem!
                        workItem = DispatchWorkItem { [weak self] in
                            guard let self else { return }
                            let shouldCancel = { workItem.isCancelled }
                            self.stabilizeElectronWindow(
                                window: workingWindow,
                                targetPosition: targetPosition,
                                targetSize: targetSize,
                                app: app,
                                appName: appDisplayName,
                                shouldCancel: shouldCancel
                            )
                            self.clearElectronStabilizer(for: pid, workItem: workItem)
                        }
                        registerElectronStabilizer(workItem, for: pid)
                        electronStabilizerQueue.async(execute: workItem)
                    }

                    debugStore.addMessage(
                        source: "WindowManager",
                        message: "Electron resize applied after \(attempt) attempts (background stabilization active)",
                        group: "Debug"
                    )
                    break
                } else {
                    // Native apps: immediate success
                    if attempt > 1 {
                        debugStore.addMessage(
                            source: "WindowManager",
                            message: "Resize stabilized after \(attempt) attempts for \(appDisplayName)",
                            group: "Debug"
                        )
                    }
                    break
                }
            }

            if attempt < maxAttempts {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Retrying resize attempt \(attempt + 1) for \(appDisplayName) (sizeMatches=\(sizeMatches), positionMatches=\(positionMatches))",
                    group: "Informal"
                )
            }
        }

        return WindowGeometryOutcome(
            finalPosition: finalPosition,
            finalSize: finalSize,
            sizeMatches: sizeMatches,
            positionMatches: positionMatches,
            attempts: attemptsUsed
        )
    }

    // Background stabilization for Electron apps - continues correcting after initial resize
    private func stabilizeElectronWindow(window: AXUIElement,
                                         targetPosition: CGPoint,
                                         targetSize: CGSize,
                                         app: NSRunningApplication,
                                         appName: String,
                                         shouldCancel: @escaping () -> Bool) {
        let epsilon: CGFloat = 1.0
        let maxStabilizationChecks = 8
        var workingWindow = window

        for check in 1...maxStabilizationChecks {
            if shouldCancel() { break }
            // Progressive delays: 60ms, 100ms, 150ms, then 200ms
            let delay: useconds_t = {
                switch check {
                case 1...2: return 60_000
                case 3...4: return 100_000
                case 5...6: return 150_000
                default: return 200_000
                }
            }()
            usleep(delay)
            if shouldCancel() { break }

            var posRef: CFTypeRef?
            var sizeRef: CFTypeRef?
            var currentPos = CGPoint.zero
            var currentSize = CGSize.zero

            if check > 1, let refreshed = resolveWindowElement(for: app, hintedElement: workingWindow) {
                workingWindow = refreshed
            }

            if AXUIElementCopyAttributeValue(workingWindow, kAXPositionAttribute as CFString, &posRef) == .success,
               let posRef, CFGetTypeID(posRef) == AXValueGetTypeID() {
                AXValueGetValue(posRef as! AXValue, .cgPoint, &currentPos)
            } else {
                break // Window might have closed or become invalid
            }

            if AXUIElementCopyAttributeValue(workingWindow, kAXSizeAttribute as CFString, &sizeRef) == .success,
               let sizeRef, CFGetTypeID(sizeRef) == AXValueGetTypeID() {
                AXValueGetValue(sizeRef as! AXValue, .cgSize, &currentSize)
            } else {
                break
            }

            let posMatches = abs(currentPos.x - targetPosition.x) < epsilon &&
                           abs(currentPos.y - targetPosition.y) < epsilon
            let sizeMatches = abs(currentSize.width - targetSize.width) < epsilon &&
                            abs(currentSize.height - targetSize.height) < epsilon

            if posMatches && sizeMatches {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Background stabilization confirmed stable for \(appName) after check \(check)",
                    group: "Debug"
                )
                break // Geometry is stable
            } else {
                if shouldCancel() { break }
                // Compositor drifted - correct it
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Background correction \(check) for \(appName) (posMatch=\(posMatches), sizeMatch=\(sizeMatches))",
                    group: "Informal"
                )

                // Re-apply geometry
                var correctSize = targetSize
                var correctPos = targetPosition
                if let axSize = AXValueCreate(.cgSize, &correctSize) {
                    _ = AXUIElementSetAttributeValue(workingWindow, kAXSizeAttribute as CFString, axSize)
                }
                if let axPosition = AXValueCreate(.cgPoint, &correctPos) {
                    _ = AXUIElementSetAttributeValue(workingWindow, kAXPositionAttribute as CFString, axPosition)
                }
            }
        }
    }

    // Convenience method to calculate the window coordinates and dimensions based on a tile's dimensions
    private func maximizeWindowIntoTileSpace() {
        // Re-validate drag origin at drop time to avoid false self-window detection after editor closed
        revalidateDragOriginBeforeApply()

        guard let tileToMaximize = currentMatchedTile else {
            return
        }

        // Never resize another window if the drag originated from our own app window
        if wasDraggingSelfWindow {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Skipped resize because window not resizable — app=TilesWM",
                group: "Error"
            )
            return
        }

        // Calculate coordinates and dimensions in GLOBAL by converting from monitor-local (no y-flip)
        var x = tileToMaximize.startX
        var y = tileToMaximize.startY
        var width = tileToMaximize.endX - tileToMaximize.startX
        var height = tileToMaximize.endY - tileToMaximize.startY
          let targetMonitorDevice = currentMatchedMonitorDevice ?? state.currentMonitorName
          if let activeProfile = activeProfile,
              let currentMonitor = activeProfile.monitors.first(where: { $0.device == targetMonitorDevice }),
              let monitorID = MonitorManager.shared.displayID(forName: currentMonitor.device),
           let runtimeMonitor = MonitorManager.shared.monitor(withID: monitorID) {
            let global = runtimeMonitor.localToGlobal(CGRect(x: x, y: y, width: width, height: height))
            x = global.minX; y = global.minY; width = global.width; height = global.height
            // Adjust Y by menu bar height to account for editor-local coordinates excluding the menu bar region
            let menuBarHeight = getMacOsTaskbarHeight(forMonitor: currentMonitor.device)
            y += menuBarHeight
          } else if let activeProfile = activeProfile,
                        let currentMonitor = activeProfile.monitors.first(where: { $0.device == targetMonitorDevice }) {
            // Fallback using stored frame offsets (top-left spaces)
            x = currentMonitor.frameX + x
            // Include menu bar height to align with visible area used by tiles
            y = currentMonitor.frameY + y + getMacOsTaskbarHeight(forMonitor: currentMonitor.device)
        }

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
            windowElement: activeDraggingAXWindow,
            coordinates: (x: Int(x), y: Int(y)),
            dimensions: (w: Int(width), h: Int(height))
        )
        activeDraggingAXWindow = nil // Clear cached reference after use
    }

    // Helper to produce an AX window for a given app (focused or first window)
    private func axWindowForApp(_ app: NSRunningApplication) -> AXUIElement? {
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var winRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &winRef) == .success,
           let winRef, CFGetTypeID(winRef) == AXUIElementGetTypeID() {
            return (winRef as! AXUIElement)
        }
        var windowsRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef) == .success,
           let arr = windowsRef as? [AXUIElement], let first = arr.first {
            return first
        }
        return nil
    }

    // If initial capture happened while our app was focused (e.g., right after closing editor),
    // re-check focus at drop time and switch to the external focused window if available.
    private func revalidateDragOriginBeforeApply() {
        guard AXIsProcessTrusted() else { return }
        guard wasDraggingSelfWindow else { return }

        let systemWide = AXUIElementCreateSystemWide()
        var appRef: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(systemWide, kAXFocusedApplicationAttribute as CFString, &appRef)
        guard err == .success, let appAX = appRef, CFGetTypeID(appAX) == AXUIElementGetTypeID() else { return }

        var pid: pid_t = 0
        AXUIElementGetPid(appAX as! AXUIElement, &pid)
        guard let running = NSRunningApplication(processIdentifier: pid) else { return }
        let bundleID = Bundle.main.bundleIdentifier
        if running.bundleIdentifier != bundleID {
            // Focus moved to an external app – treat as valid drag target now
            if let win = axWindowForApp(running) {
                activeDraggingAXWindow = win
            }
            wasDraggingSelfWindow = false
            debugStore.addMessage(
                source: "WindowManager",
                message: "Revalidated drag origin at drop time: now targeting \(running.localizedName ?? "Unknown") PID=\(pid)",
                group: "Informal"
            )
        }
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

        // Create highlight view whose opacity comes from active profile's highlight slider mapping.
        let highlightView = NSView(frame: NSRect(origin: .zero, size: rect.size))
        highlightView.wantsLayer = true
        let profile = self.activeProfile
        // Slider user-facing range is 0.05 ... 1.00. Normalize to 0..1 before interpolation so that
        // 0.05 corresponds exactly to the defined minimal visibility (7.5% / 5% / 10%).
        let raw = min(max(profile?.tileOverlayOpacity ?? 1.0, 0.05), 1.0)
        let normalized = (raw - 0.05) / (1.0 - 0.05)
        let backgroundAlpha = 0.075 + (1.0 - 0.075) * normalized
        let strokeAlphaHighlighted = 0.10 + (1.0 - 0.10) * normalized
    let accent = ColorStore.shared.accentNSColor
    highlightView.layer?.backgroundColor = accent.withAlphaComponent(backgroundAlpha).cgColor
        highlightView.layer?.borderWidth = 2
    highlightView.layer?.borderColor = accent.withAlphaComponent(strokeAlphaHighlighted).cgColor
        highlightView.autoresizingMask = [.width, .height]

        window.contentView = highlightView
        return window
    }

    // Refresh the overlay window's layer colors based on the current active profile's highlight slider value
    private func updateOverlayWindowAppearance() {
        guard let highlightView = overlayWindow?.contentView, let layer = highlightView.layer, let profile = activeProfile else { return }
        let raw = min(max(profile.tileOverlayOpacity, 0.05), 1.0)
        let normalized = (raw - 0.05) / (1.0 - 0.05)
        let backgroundAlpha = 0.075 + (1.0 - 0.075) * normalized
        let strokeAlphaHighlighted = 0.10 + (1.0 - 0.10) * normalized
    let accent = ColorStore.shared.accentNSColor
    layer.backgroundColor = accent.withAlphaComponent(backgroundAlpha).cgColor
    layer.borderColor = accent.withAlphaComponent(strokeAlphaHighlighted).cgColor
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
                // Reset drag-context flags
                wasDraggingSelfWindow = false

                // Start matching and show overlay IMMEDIATELY to avoid UI delay
                startTileMatching()
                showEditorViewAsTransparentOverlay()

                // Capture focused window asynchronously so slow AX queries (e.g., Electron)
                // don't block overlay presentation
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    guard let self = self else { return }
                    let captured = self.captureCurrentFocusedAXWindow()
                    DispatchQueue.main.async { [weak self] in
                        self?.activeDraggingAXWindow = captured
                    }
                }

                // Small delayed revalidation in case focus just changed (e.g., after closing editor)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                    guard let self = self else { return }
                    if self.activeDraggingAXWindow == nil || self.wasDraggingSelfWindow {
                        // Try again off the main thread
                        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                            guard let self = self else { return }
                            let recaptured = self.captureCurrentFocusedAXWindow()
                            DispatchQueue.main.async { [weak self] in
                                self?.activeDraggingAXWindow = recaptured
                            }
                        }
                    }
                }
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
                // Reset flags at end of action
                wasDraggingSelfWindow = false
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

    // Capture focused AX window via system-wide element, skipping our own process and remembering last external PID
    private func captureCurrentFocusedAXWindow() -> AXUIElement? {
        guard AXIsProcessTrusted() else { return nil }
        let systemWide = AXUIElementCreateSystemWide()
        let selfBundle = Bundle.main.bundleIdentifier

        func attemptWindow(for app: NSRunningApplication) -> AXUIElement? {
            resolveWindowElement(for: app)
        }

        var sawSelfFocus = false
        for _ in 0..<6 { // ~6 * 40ms = 240ms max
            var appRef: CFTypeRef?
            let appErr = AXUIElementCopyAttributeValue(systemWide, kAXFocusedApplicationAttribute as CFString, &appRef)
            if appErr == .success, let appAX = appRef, CFGetTypeID(appAX) == AXUIElementGetTypeID() {
                var pid: pid_t = 0
                AXUIElementGetPid(appAX as! AXUIElement, &pid)
                if let running = NSRunningApplication(processIdentifier: pid) {
                    if running.bundleIdentifier != selfBundle { // external app
                        if let win = attemptWindow(for: running) {
                            lastExternalWindowPID = pid
                            wasDraggingSelfWindow = false
                            debugStore.addMessage(
                                source: "WindowManager",
                                message: "Captured external focused window: \(running.localizedName ?? "Unknown") PID=\(pid)",
                                group: "Debug"
                            )
                            return win
                        }
                    } else {
                        // Focused app is TilesWM; this can be transient right after closing editor
                        sawSelfFocus = true
                        usleep(40_000)
                        continue
                    }
                }
            }
            usleep(40_000) // Wait and retry
        }

        // If we repeatedly saw self focus and never captured an external window, abort capture for safety
        if sawSelfFocus {
            wasDraggingSelfWindow = true
            debugStore.addMessage(
                source: "WindowManager",
                message: "Capture aborted after retries — TilesWM remained focused.",
                group: "Informal"
            )
            return nil
        }

        // Fallback chain when direct capture failed: (1) GlobalStore active PID -> (2) remembered PID -> (3) CGWindowList
        // If our app was focused, skip fallbacks to avoid resizing a different app
        if wasDraggingSelfWindow {
            debugStore.addMessage(
                source: "WindowManager",
                message: "Capture aborted: TilesWM was focused; external fallbacks suppressed.",
                group: "Informal"
            )
            return nil
        }
        if let activePidStr = globalStore.global.activeWindowPid,
           let activePid = pid_t(activePidStr), let activeApp = NSRunningApplication(processIdentifier: activePid),
           activeApp.bundleIdentifier != Bundle.main.bundleIdentifier,
           let win = attemptWindow(for: activeApp) {
            lastExternalWindowPID = activePid
            debugStore.addMessage(
                source: "WindowManager",
                message: "Capture fallback (GlobalStore.activeWindowPid) succeeded PID=\(activePid)",
                group: "Informal"
            )
            return win
        }
        if let lastPid = lastExternalWindowPID, let rememberedApp = NSRunningApplication(processIdentifier: lastPid) {
            if let win = attemptWindow(for: rememberedApp) {
                debugStore.addMessage(
                    source: "WindowManager",
                    message: "Capture fallback (remembered PID) succeeded PID=\(lastPid)",
                    group: "Informal"
                )
                return win
            }
        }
        if let cgPid = frontmostExternalPID(), let cgApp = NSRunningApplication(processIdentifier: cgPid), let cgWin = attemptWindow(for: cgApp) {
            lastExternalWindowPID = cgPid
            debugStore.addMessage(
                source: "WindowManager",
                message: "Capture fallback (CGWindowList) succeeded PID=\(cgPid)",
                group: "Informal"
            )
            return cgWin
        }

        debugStore.addMessage(
            source: "WindowManager",
            message: "Failed to capture external focused window (all attempts + fallbacks)",
            group: "Error"
        )
        return nil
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
