// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Cocoa
import ApplicationServices
import SwiftUI
import Combine

final class WindowObserver {
    static let shared = WindowObserver()
    private let globalStore: GlobalStore
    private let debugStore: DebugStore
    private var currentActiveWindow: String?
    private var timer: Timer?
    private var frontmostApp: NSRunningApplication?
    private var isDragging: Bool = false
    private var isMouseDown: Bool = false
    private var lastWindowPosition: CGPoint?
    private var currentWindowPosition: CGPoint?
    private var lastWindowSize: CGSize?
    private var currentWindowSize: CGSize?
    private var windowCheckTimer: Timer?
    private var windowCheckInterval: TimeInterval = 0.1
    private var previousWindowElement: AXUIElement?
    // Track the window element we're monitoring during a mouse-down session to avoid false positives
    private var monitoredWindowElement: AXUIElement?
    // Flag set by capture to signal that the window element changed this tick
    private var windowElementChangedThisTick: Bool = false
    private var isEnabled: Bool = true

    // Add a property to track previous enabled state to prevent duplicate logging
    private var wasEnabled: Bool = true

    // Add properties for debug message throttling
    private var lastDebugMessageTime = Date()
    private let debugMessageMinInterval: TimeInterval = 1.0  // Minimum time between same debug messages

    // Threshold for position changes that constitute a drag - reduce dynamically for Always Active mode
    private var dragThreshold: CGFloat = 3.0

    private var workspaceNotificationCenter: NotificationCenter {
        return NSWorkspace.shared.notificationCenter
    }

    // Thread-safe flag to avoid UI calls from background threads
    private var editorViewPresent: Bool = false
    private let editorCheckQueue = DispatchQueue(label: "com.tileswm.editorcheck")

    // Add a property to track when we're in a drag operation
    private var isDragOperation: Bool = false

    // Add properties for debug message throttling
    private var lastDisabledMessageTime = Date(timeIntervalSince1970: 0)
    private var lastEnabledMessageTime = Date(timeIntervalSince1970: 0)
    private let debugMessageThrottleInterval: TimeInterval = 1.0

    // Add a property to track active resize operations
    private var isResizeInProgress: Bool = false
    private var resizeStartTime: Date?
    private let resizeGracePeriod: TimeInterval = 0.5

    // Add properties to handle rapid state transitions
    private var lastStateChangeTime = Date()
    private let minimumStateChangeInterval: TimeInterval = 0.05 // 50ms debounce
    private var pendingStateUpdate: DispatchWorkItem?
    private let stateUpdateQueue = DispatchQueue(label: "com.tileswm.stateupdate", qos: .userInteractive)

    // Add a property to track drawing operations specifically
    private var isInDrawingOperation: Bool = false
    private var drawingModeTimeout: Timer?
    private let drawingModeInterval: TimeInterval = 2.0 // Time until drawing mode exits

    // Track the last filtered TilesWM window to avoid spam logging
    private var lastFilteredWindow: String?

    private var cancellables = Set<AnyCancellable>()

    private init() {
        self.globalStore = GlobalStore.shared
        self.debugStore = DebugStore.shared

        // Set up a notification observer to detect when editor windows appear or disappear
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidAppear),
            name: NSWindow.didBecomeKeyNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowWillClose),
            name: NSWindow.willCloseNotification,
            object: nil
        )

        globalStore.$global
            .map { $0.effectiveUtilityKey }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] key in
                self?.updateDragDetectionParameters(for: key)
            }
            .store(in: &cancellables)

        setupAccessibilityPermissions()
        setupWorkspaceNotifications()
        self.startMonitoring()

        // Initial check for editor windows on main thread
        DispatchQueue.main.async { [weak self] in
            self?.updateEditorWindowPresence()
        }
    }

    @objc private func windowDidAppear(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.updateEditorWindowPresence()
        }
    }

    @objc private func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.updateEditorWindowPresence()
        }
    }

    // External hook to force a re-evaluation when overlay/editor windows are opened/closed
    func refreshEditorWindowPresence() {
        DispatchQueue.main.async { [weak self] in
            self?.updateEditorWindowPresence()
        }
    }

    private func updateEditorWindowPresence() {
        // Only call this on the main thread
        assert(Thread.isMainThread, "updateEditorWindowPresence must be called on main thread")

        // Check for ProfileEditorView windows
        let hasEditorWindow = NSApp.windows.contains(where: { window in
            window.contentViewController is NSHostingController<ProfileEditorView> ||
            window.contentView?.subviews.contains(where: { $0 is NSHostingView<ProfileEditorView> }) ?? false
        })

        // Update our thread-safe flag and log only when the state actually changes
        let newState = hasEditorWindow ||
                       ProfileEditorViewController.isRegularWindowOpen ||
                       ProfileEditorViewController.isOverlayWindowOpen

        let stateChanged = editorCheckQueue.sync { () -> Bool in
            let changed = editorViewPresent != newState
            editorViewPresent = newState
            return changed
        }

        guard stateChanged else { return }

        debugStore.addMessage(
            source: "WindowObserver",
            message: "Editor window presence updated: \(editorViewPresent)",
            group: "Debug"
        )
    }

    private func setupAccessibilityPermissions() {
        // Check accessibility permission state without triggering a system prompt.
        // The prompt should only appear when the user explicitly requests it
        // via the Onboarding "Grant Access" action.
        let accessibilityEnabled = AXIsProcessTrusted()

        if !accessibilityEnabled {
            debugStore.addMessage(
                source: "WindowObserver",
                message: "Accessibility permissions are required for full functionality",
                group: "Debug"
            )
        }
    }

    private func setupWorkspaceNotifications() {
        workspaceNotificationCenter.addObserver(
            self,
            selector: #selector(activeApplicationDidChange),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )

        workspaceNotificationCenter.addObserver(
            self,
            selector: #selector(activeSpaceDidChange),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )

        // Add observer for window focus changes within the same app
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidBecomeKey),
            name: NSWindow.didBecomeKeyNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidResignKey),
            name: NSWindow.didResignKeyNotification,
            object: nil
        )
    }

    @objc private func activeApplicationDidChange(_ notification: Notification) {
        // If drawing mode is active only skip while user is interacting (mouse down/dragging)
        if isInDrawingOperation && (isMouseDown || isDragging || isDragOperation) {
            debugStore.addMessage(
                source: "WindowObserver",
                message: "Skipping active app change because isInDrawingOperation is true and interaction in progress",
                group: "Debug"
            )
            return
        }

        // If we're in the middle of a resize operation, don't immediately respond to app changes
        // This prevents the editor from closing when the cursor hits the menu bar during resize
        if isMouseDown && (isDragging || isDragOperation) {
            // Mark that we're in a resize operation
            isResizeInProgress = true
            resizeStartTime = Date()

            // Add a delayed check to update after the operation is likely complete
            DispatchQueue.main.asyncAfter(deadline: .now() + resizeGracePeriod) { [weak self] in
                guard let self = self else { return }
                // If the mouse is still down, we're still in the operation so don't update
                if !self.isMouseDown {
                    self.isResizeInProgress = false
                    self.updateActiveWindowData()
                }
            }
            return
        }

        // Only update if we're not in a resize operation
        if !isResizeInProgress {
            updateActiveWindowData()
        }
    }

    @objc private func activeSpaceDidChange(_ notification: Notification) {
        // Skip if we're in a drawing operation
        if isInDrawingOperation {
            debugStore.addMessage(
                source: "WindowObserver",
                message: "Skipping space change because isInDrawingOperation is true",
                group: "Debug"
            )
            return
        }

        // Similar protection for space changes
        if !isResizeInProgress {
            updateActiveWindowData()
        }
    }

    @objc private func windowDidBecomeKey(_ notification: Notification) {
        // Skip if we're in a drawing operation
        if isInDrawingOperation {
            return
        }

        // Update active window data when any window becomes key
        if !isResizeInProgress {
            // Use a small delay to ensure the window change is fully processed
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.updateActiveWindowData()
            }
        }
    }

    @objc private func windowDidResignKey(_ notification: Notification) {
        // Skip if we're in a drawing operation
        if isInDrawingOperation {
            return
        }

        // Update active window data when any window resigns key status
        if !isResizeInProgress {
            // Use a small delay to ensure the window change is fully processed
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.updateActiveWindowData()
            }
        }
    }

    // Start monitoring the active window
    private func startMonitoring() {
        // Initial check to set the current window
        updateActiveWindowData()

        // Start a timer to check more frequently for window changes
        // Reduce frequency from 0.2 to 0.5 seconds to reduce system load
        // Ensure timer is scheduled on the main run loop
        DispatchQueue.main.async {
            self.timer = Timer.scheduledTimer(timeInterval: 0.5, target: self, selector: #selector(self.updateActiveWindowData), userInfo: nil, repeats: true)
            if let timer = self.timer {
                RunLoop.main.add(timer, forMode: .common)
            }
        }

        // Start a more frequent timer for window position checks - make it run on main thread
        // Reduce frequency from 0.05 to 0.1 to reduce system load and errors
        DispatchQueue.main.async {
            self.scheduleWindowCheckTimer(interval: self.windowCheckInterval)
        }

        debugStore.addMessage(
            source: "WindowObserver",
            message: "WindowObserver started successfully - monitoring active window",
            group: "Informal"
        )
    }

    private func scheduleWindowCheckTimer(interval: TimeInterval) {
        if Thread.isMainThread == false {
            DispatchQueue.main.async { [weak self] in
                self?.scheduleWindowCheckTimer(interval: interval)
            }
            return
        }

        if let existingTimer = windowCheckTimer, abs(existingTimer.timeInterval - interval) < 0.0001 {
            return
        }

        windowCheckTimer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.checkWindowPositionForDrag()
        }
        windowCheckTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func updateDragDetectionParameters(for utilityKey: UtilityKey) {
    let interval = UtilityKeyBehavior.windowCheckInterval(for: utilityKey)
    let threshold = UtilityKeyBehavior.dragThreshold(for: utilityKey)

        let intervalChanged = abs(interval - windowCheckInterval) > 0.0001 || windowCheckTimer == nil
        let thresholdChanged = abs(threshold - dragThreshold) > 0.0001

        windowCheckInterval = interval
        dragThreshold = threshold

        if intervalChanged {
            scheduleWindowCheckTimer(interval: interval)
        }

        if intervalChanged || thresholdChanged {
            let intervalString = String(format: "%.3f", interval)
            let thresholdString = String(format: "%.2f", threshold)
            debugStore.addMessage(
                source: "WindowObserver",
                message: "Drag detection tuned for \(utilityKey.isAlwaysActive ? "Always-Active" : "modifier") mode (interval=\(intervalString)s threshold=\(thresholdString))",
                group: "Debug"
            )
        }
    }

    // Stop the monitoring when the object is deallocated
    private func stopMonitoring() {
        timer?.invalidate()
        windowCheckTimer?.invalidate()
    }

    // Update the function to be more comprehensive and thread-safe
    private func shouldSkipProcessing() -> Bool {
        // First check if observer is explicitly disabled
        if !isEnabled {
            return true
        }

        // Use our thread-safe flag instead of UI calls
        var shouldSkip = false
        editorCheckQueue.sync {
            shouldSkip = editorViewPresent
        }

        return shouldSkip
    }

    // Update the active window and notify GlobalStore
    @objc private func updateActiveWindowData() {
        // Skip only if we are in drawing mode AND actively interacting; otherwise allow updates
        if (isInDrawingOperation && (isMouseDown || isDragging || isDragOperation)) || shouldSkipProcessing() {
            return
        }

        // Always compute fallbacks via NSWorkspace (doesn't require AX)
        let workspaceApp = NSWorkspace.shared.frontmostApplication
        let fallbackTitle = workspaceApp?.localizedName ?? "Unknown App"
        let fallbackPid = workspaceApp?.processIdentifier

        // If accessibility is not available, still update with fallbacks
        guard AXIsProcessTrusted() else {
            DispatchQueue.main.async {
                self.globalStore.updateActiveWindowData(fallbackTitle, pid: fallbackPid)
            }
            return
        }

        // Non-throwing path: get active window if available, otherwise gracefully fall back
        let newActiveWindow = getActiveWindow()

        // Always update if we have a frontmost app, even without specific window details
        if let app = frontmostApp ?? workspaceApp {
            let windowRef = newActiveWindow ?? "app:\(app.processIdentifier)"

            // Extract the window title from the windowRef for display
            let windowTitle: String
            if let activeWindow = newActiveWindow {
                // Extract title from "pid:title" format
                let components = activeWindow.split(separator: ":", maxSplits: 1)
                windowTitle = components.count > 1 ? String(components[1]) : (app.localizedName ?? "Unknown App")
            } else {
                windowTitle = app.localizedName ?? "Unknown App"
            }

            // Always update the GlobalStore, even if the window reference hasn't changed
            // because the window title might have changed
            if windowRef != currentActiveWindow {
                currentActiveWindow = windowRef

                // Use main thread for UI updates
                DispatchQueue.main.async {
                    self.globalStore.updateActiveWindowData(windowTitle, pid: app.processIdentifier)
                }
            } else {
                // Even if the window reference is the same, still update occasionally
                // in case the window title has changed
                DispatchQueue.main.async {
                    self.globalStore.updateActiveWindowData(windowTitle, pid: app.processIdentifier)
                }
            }
        } else {
            // No app reference — use fallback
            DispatchQueue.main.async {
                self.globalStore.updateActiveWindowData(fallbackTitle, pid: fallbackPid)
            }
        }

        // Always explicitly update the dragging state in the global store to ensure synchronization
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.globalStore.updateDraggingState(self.isDragging)
        }
    }

    // Update mouse down state handling
    func updateMouseDownState(_ isMouseDown: Bool) {
        // Cancel any pending state updates and timers to avoid race conditions
        pendingStateUpdate?.cancel()
        drawingModeTimeout?.invalidate()

        // Always immediately update the internal state
        self.isMouseDown = isMouseDown

        // Always immediately update GlobalStore on the main thread
        DispatchQueue.main.async {
            self.globalStore.updateMouseDownState(isMouseDown)
        }

        // If a new mouse down occurs while we think editor windows are present,
        // refresh presence to avoid stale skip state between operations (new macOS behavior)
        if isMouseDown {
            DispatchQueue.main.async { [weak self] in
                self?.updateEditorWindowPresence()
            }
        }

        // For fast drawing, we want to respond immediately without debouncing
        if isInDrawingOperation {
            // Handle the state change immediately for drawing operations
            handleStateChangeImmediately(isMouseDown: isMouseDown)

            // Reset drawing mode timer
            if isMouseDown {
                setupDrawingModeTimeout()
            }
            return
        }

        // Create a new work item for the state transition logic
        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self else { return }

            self.handleStateChangeImmediately(isMouseDown: isMouseDown)

            // Update the last state change time
            self.lastStateChangeTime = Date()
        }

        // Store the work item reference
        pendingStateUpdate = workItem

        // Check if we need to debounce
        let now = Date()
        let shouldDebounce = now.timeIntervalSince(lastStateChangeTime) < minimumStateChangeInterval

        // If we're handling mouse down and drawing operations, minimize delay
        if isMouseDown {
            // Drawing operations should start fast
            isInDrawingOperation = true
            setupDrawingModeTimeout()
            stateUpdateQueue.async(execute: workItem)
        } else if shouldDebounce {
            // For other operations, debounce as needed
            stateUpdateQueue.asyncAfter(
                deadline: .now() + minimumStateChangeInterval,
                execute: workItem
            )
        } else {
            stateUpdateQueue.async(execute: workItem)
        }
    }

    // Extract the state change logic to a separate method for clarity
    private func handleStateChangeImmediately(isMouseDown: Bool) {
        if !isMouseDown {
            // Handle mouse up
            if isDragging || isDragOperation || isResizeInProgress {
                isDragging = false
                isDragOperation = false
                isResizeInProgress = false
                resizeStartTime = nil

                // Signal the end of dragging to GlobalStore - ALWAYS on main thread
                DispatchQueue.main.async {
                    self.globalStore.updateDraggingState(false)
                }

                // Throttled logging - only log if debug mode is enabled and sufficient time has passed
                let now = Date()
                if globalStore.global.isAdvancedDebugEnabled && now.timeIntervalSince(lastDebugMessageTime) >= debugMessageMinInterval {
                    // Log on main thread to prevent UI thread issues
                    DispatchQueue.main.async {
                        self.debugStore.addMessage(
                            source: "WindowObserver",
                            message: "Mouse button released, dragging state reset",
                            group: "Debug"
                        )
                    }
                    lastDebugMessageTime = now
                }
            }

            // Do a deferred update if needed
            if isResizeInProgress {
                isResizeInProgress = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                    guard let self = self else { return }
                    // Call on main thread since it may update UI state
                    DispatchQueue.main.async {
                        self.updateActiveWindowData()
                    }
                }
            }

            lastWindowPosition = nil
            currentWindowPosition = nil
            lastWindowSize = nil
            currentWindowSize = nil
            monitoredWindowElement = nil
            windowElementChangedThisTick = false
        } else if !shouldSkipProcessing() {
            // On mouse down, if we're not skipping processing, capture window position
            captureCurrentWindowPosition()
        }
    }

    // Setup a timeout to exit drawing mode after period of inactivity
    private func setupDrawingModeTimeout() {
        drawingModeTimeout?.invalidate()
        drawingModeTimeout = Timer.scheduledTimer(withTimeInterval: drawingModeInterval, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.isInDrawingOperation = false
        }
    }

    // Function to get the current active window title
    private func getActiveWindow() -> String? {
        // Get frontmost application; if unavailable, we can't provide window info
        frontmostApp = NSWorkspace.shared.frontmostApplication
        guard let frontmostApp = frontmostApp else {
            return nil
        }

        // Access the focused window via AX; on failure, gracefully return nil
        let appRef = AXUIElementCreateApplication(frontmostApp.processIdentifier)

        var windowElement: CFTypeRef?
        let windowResult = AXUIElementCopyAttributeValue(appRef, kAXFocusedWindowAttribute as CFString, &windowElement)
        guard windowResult == .success, let window = windowElement, CFGetTypeID(window) == AXUIElementGetTypeID() else {
            return nil
        }
        let axWindow = window as! AXUIElement

        // Obtain window title; if unavailable, fall back to app name by returning nil
        var titleRef: CFTypeRef?
        let titleResult = AXUIElementCopyAttributeValue(axWindow, kAXTitleAttribute as CFString, &titleRef)
        guard titleResult == .success, let title = titleRef as? String else {
            return nil
        }

        // Filter out TilesWM's own windows (Settings, About) to prevent them from
        // triggering overlay behavior in Always Active mode.
        // Note: Onboarding window is NOT filtered because it needs to be draggable/resizable
        // so users can test the tile overlay feature during onboarding.
        let tileswmWindowTitles = [
            Theme.Window.settings.title,
            Theme.Window.about.title
        ]
        if tileswmWindowTitles.contains(title) {
            // Only log when the filtered window changes to avoid spam
            if globalStore.global.isAdvancedDebugEnabled && lastFilteredWindow != title {
                debugStore.addMessage(
                    source: "WindowObserver",
                    message: "Filtered out TilesWM window: \(title)",
                    group: "Debug"
                )
                lastFilteredWindow = title
            }
            return nil
        }

        // Clear the last filtered window if we're now tracking a different window
        if lastFilteredWindow != nil {
            lastFilteredWindow = nil
        }

        return "\(frontmostApp.processIdentifier):\(title)"
    }

    // New function to check the window position for drag detection
    private func checkWindowPositionForDrag() {
        // Early return if accessibility is not available to prevent API errors
        guard AXIsProcessTrusted() else {
            // Don't spam debug messages about accessibility
            return
        }

        // If mouse isn't down, we can't be dragging - ALWAYS update this state
        if !isMouseDown {
            if isDragging {
                isDragging = false
                isDragOperation = false  // Reset drag operation flag
                // Always use main thread for UI updates
                DispatchQueue.main.async {
                    self.globalStore.updateDraggingState(false)
                }
            }

            // After ensuring state is updated, return if processing should be skipped
            if shouldSkipProcessing() {
                return
            }
        } else {
            // Use comprehensive check for whether to skip processing
            if shouldSkipProcessing() {
                return
            }

            // Store previous position
            let previousPosition = currentWindowPosition
            let previousSize = currentWindowSize

            // Get current position - with error handling
            do {
                try captureCurrentWindowPositionSafely()
            } catch {
                // Silently handle errors to prevent log spam
                return
            }

            // If the window element changed during this tick, do not treat this as a drag
            if windowElementChangedThisTick {
                // Reset previous reference to avoid false delta calculations
                lastWindowPosition = currentWindowPosition
                lastWindowSize = currentWindowSize
                windowElementChangedThisTick = false
                return
            }

            // Compare with the last known position to detect dragging
            if let previousPos = previousPosition, let currentPos = currentWindowPosition,
               let previousSz = previousSize, let currentSz = currentWindowSize {
                let deltaX = abs(currentPos.x - previousPos.x)
                let deltaY = abs(currentPos.y - previousPos.y)
                let deltaWidth = abs(currentSz.width - previousSz.width)
                let deltaHeight = abs(currentSz.height - previousSz.height)

                // Only consider it a drag if position changed BUT size did NOT change
                // If size changed, it's a resize operation, not a drag
                let positionChanged = deltaX > dragThreshold || deltaY > dragThreshold
                let sizeChanged = deltaWidth > 1.0 || deltaHeight > 1.0  // Small tolerance for rounding

                if positionChanged && !sizeChanged {
                    if !isDragging {
                        isDragging = true
                        isDragOperation = true  // Set the drag operation flag
                        // Always use main thread for UI updates
                        DispatchQueue.main.async { [weak self] in
                            guard let self = self else { return }
                            self.globalStore.updateDraggingState(true)
                            self.debugStore.addMessage(
                                source: "WindowObserver",
                                message: "Window drag detected: moved (\(String(format: "%.1f", deltaX)), \(String(format: "%.1f", deltaY)))",
                                group: "Debug"
                            )
                        }
                    }
                } else if sizeChanged {
                    // Window is being resized, not dragged - ignore this and reset drag state
                    if isDragging || isDragOperation {
                        isDragging = false
                        isDragOperation = false
                        DispatchQueue.main.async { [weak self] in
                            guard let self = self else { return }
                            self.globalStore.updateDraggingState(false)
                            if self.globalStore.global.isAdvancedDebugEnabled {
                                self.debugStore.addMessage(
                                    source: "WindowObserver",
                                    message: "Window resize detected (not drag): size changed by (\(String(format: "%.1f", deltaWidth)), \(String(format: "%.1f", deltaHeight)))",
                                    group: "Debug"
                                )
                            }
                        }
                    }
                } else {
                    // If we're in a drag operation but temporarily stopped moving,
                    // maintain the dragging state (don't reset it)
                    if isDragOperation {
                        isDragging = true
                        // Always use main thread for UI updates
                        DispatchQueue.main.async {
                            self.globalStore.updateDraggingState(true)
                        }
                    }
                }
            }
        }
    }

    // Capture the current window position
    private func captureCurrentWindowPosition() {
        do {
            try captureCurrentWindowPositionSafely()
        } catch {
            // Silently handle errors to prevent debug spam during idle
        }
    }

    // Safe version of position capture with proper error handling
    private func captureCurrentWindowPositionSafely() throws {
        // Use comprehensive check for whether to skip processing
        if shouldSkipProcessing() {
            return
        }

        guard let frontmostApp = NSWorkspace.shared.frontmostApplication else {
            throw WindowObserverError.noFrontmostApp
        }

        // Update our stored reference
        self.frontmostApp = frontmostApp

        let appRef = AXUIElementCreateApplication(frontmostApp.processIdentifier)
        var windowElement: CFTypeRef?
        let windowResult = AXUIElementCopyAttributeValue(appRef, kAXFocusedWindowAttribute as CFString, &windowElement)

        guard windowResult == .success, let window = windowElement else {
            throw WindowObserverError.windowElementNotFound
        }

        // Use safe casting with proper error handling
        guard CFGetTypeID(window) == AXUIElementGetTypeID() else {
            throw WindowObserverError.windowElementNotFound
        }
        let axWindow = window as! AXUIElement

        // Ensure we only consider real windows for movement-based dragging
        if !isAXWindowElement(axWindow) {
            throw WindowObserverError.windowElementNotFound
        }

        // Filter out TilesWM's own windows to prevent drag detection on Settings and About.
        // Note: Onboarding window is NOT filtered because it's intentionally draggable/resizable
        // so users can interact with tiles during the onboarding tutorial.
        var titleRef: CFTypeRef?
        let titleResult = AXUIElementCopyAttributeValue(axWindow, kAXTitleAttribute as CFString, &titleRef)
        if titleResult == .success, let title = titleRef as? String {
            let tileswmWindowTitles = [
                Theme.Window.settings.title,
                Theme.Window.about.title
            ]
            if tileswmWindowTitles.contains(title) {
                if globalStore.global.isAdvancedDebugEnabled {
                    debugStore.addMessage(
                        source: "WindowObserver",
                        message: "Skipping drag detection for TilesWM window: \(title)",
                        group: "Debug"
                    )
                }
                throw WindowObserverError.windowElementNotFound
            }
        }

        // Store reference to window for efficient comparison
        previousWindowElement = axWindow

        // Initialize or validate monitored element for this mouse-down session
        if isMouseDown {
            if let monitored = monitoredWindowElement {
                if !CFEqual(monitored, axWindow) {
                    // The focused window changed while mouse is down; reset tracking and ignore this tick
                    monitoredWindowElement = axWindow
                    lastWindowPosition = nil
                    currentWindowPosition = nil
                    lastWindowSize = nil
                    currentWindowSize = nil
                    windowElementChangedThisTick = true
                    return
                }
            } else {
                monitoredWindowElement = axWindow
                windowElementChangedThisTick = true // first capture after mouse down; avoid false positive
            }
        }

        // Get the position of the window
        var positionRef: CFTypeRef?
        let positionResult = AXUIElementCopyAttributeValue(axWindow, kAXPositionAttribute as CFString, &positionRef)

        if positionResult == .success, let positionValue = positionRef {
            // Safe casting with proper error handling
            guard CFGetTypeID(positionValue) == AXValueGetTypeID() else {
                throw WindowObserverError.windowElementNotFound
            }
            let axValue = positionValue as! AXValue
            var position = CGPoint.zero
            if AXValueGetValue(axValue, .cgPoint, &position) {
                // Set last position if not set yet
                if lastWindowPosition == nil {
                    lastWindowPosition = position
                }
                currentWindowPosition = position
            } else {
                throw WindowObserverError.windowElementNotFound
            }
        } else {
            throw WindowObserverError.windowElementNotFound
        }

        // Get the size of the window
        var sizeRef: CFTypeRef?
        let sizeResult = AXUIElementCopyAttributeValue(axWindow, kAXSizeAttribute as CFString, &sizeRef)

        if sizeResult == .success, let sizeValue = sizeRef {
            // Safe casting with proper error handling
            guard CFGetTypeID(sizeValue) == AXValueGetTypeID() else {
                throw WindowObserverError.windowElementNotFound
            }
            let axValue = sizeValue as! AXValue
            var size = CGSize.zero
            if AXValueGetValue(axValue, .cgSize, &size) {
                // Set last size if not set yet
                if lastWindowSize == nil {
                    lastWindowSize = size
                }
                currentWindowSize = size
            } else {
                throw WindowObserverError.windowElementNotFound
            }
        } else {
            throw WindowObserverError.windowElementNotFound
        }
    }

    // Verify the AX element represents a window role
    private func isAXWindowElement(_ element: AXUIElement) -> Bool {
        var roleRef: CFTypeRef?
        let roleResult = AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleRef)
        if roleResult == .success, let role = roleRef as? String {
            return role == kAXWindowRole as String
        }
        return false
    }

    // Function to safely add debug messages with throttling
    private func addThrottledDebugMessage(message: String, group: String) {
        let now = Date()
        if now.timeIntervalSince(lastDebugMessageTime) >= debugMessageMinInterval {
            debugStore.addMessage(
                source: "WindowObserver",
                message: message,
                group: group
            )
            lastDebugMessageTime = now
        }
    }

    // Update the setEnabled method to throttle debug messages
    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled

        if !enabled {
            // Clean up state when disabled
            isDragging = false
            isMouseDown = false
            lastWindowPosition = nil
            currentWindowPosition = nil
            lastWindowSize = nil
            currentWindowSize = nil
            globalStore.updateDraggingState(false)
            globalStore.updateMouseDownState(false)

            // Ensure our thread-safe flag is set when manually disabling
            editorCheckQueue.sync {
                editorViewPresent = true
            }

            // Add extra debugging - but throttle it to prevent spamming
            let now = Date()
            if now.timeIntervalSince(lastDisabledMessageTime) >= debugMessageThrottleInterval {
                debugStore.addMessage(
                    source: "WindowObserver",
                    message: "WindowObserver disabled - all state reset",
                    group: "Debug"
                )
                lastDisabledMessageTime = now
            }
        } else {
            // When re-enabling, check if we actually should be enabled
            // Clear cached presence first to prevent stale skip
            editorCheckQueue.sync { editorViewPresent = false }
            DispatchQueue.main.async { [weak self] in
                self?.updateEditorWindowPresence()
            }

            // Throttle the enabled messages too
            let now = Date()
            if now.timeIntervalSince(lastEnabledMessageTime) >= debugMessageThrottleInterval {
                debugStore.addMessage(
                    source: "WindowObserver",
                    message: "WindowObserver enabled - checking for editor windows",
                    group: "Debug"
                )
                lastEnabledMessageTime = now
            }
        }
    }

    // New function to explicitly enable drawing mode - with more aggressive thread safety
    func enableDrawingMode(_ enabled: Bool) {
        // Ensure we don't cause view update cycle issues with additional async
        let task = DispatchWorkItem { [weak self] in
            guard let self = self else { return }

            // Always execute on main thread to prevent race conditions
            if Thread.isMainThread {
                self.setDrawingModeInternal(enabled)
            } else {
                DispatchQueue.main.async {
                    self.setDrawingModeInternal(enabled)
                }
            }
        }

        // Schedule with tiny delay to avoid view update cycles
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: task)
    }

    // Internal implementation that's always called on main thread
    private func setDrawingModeInternal(_ enabled: Bool) {
        isInDrawingOperation = enabled

        // When entering drawing mode, suspend other operations that might cause UI updates
        if enabled {
            // Cancel any pending state updates to avoid race conditions
            pendingStateUpdate?.cancel()

            // Temporarily suspend window check timer to reduce UI updates
            windowCheckTimer?.fireDate = Date.distantFuture

            // Disable the observer to prevent any interference
            setEnabled(false)

            setupDrawingModeTimeout()
        } else {
            // Resume normal operation
            windowCheckTimer?.fireDate = Date()
            drawingModeTimeout?.invalidate()

            // Re-enable the observer after a safe delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                self.setEnabled(true)
            }
        }

        // Log the mode change with throttling
        addThrottledDebugMessage(
            message: "Drawing mode \(enabled ? "enabled" : "disabled")",
            group: "Debug"
        )
    }

    // Add error enum
    enum WindowObserverError: Error {
        case noFrontmostApp
        case windowElementNotFound
        case windowTitleNotFound
    }

    deinit {
        stopMonitoring()
        workspaceNotificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }
}
