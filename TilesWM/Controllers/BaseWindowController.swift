// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit
// Debug logging helper
private let _debugStore_baseWindow = DebugStore.shared

enum SettingsWindowMetrics {
    static let minHeight: CGFloat = 590
    static let maxHeight: CGFloat = 1162
}

enum WindowType: String {
    case about
    case settings
    case preferences
    case error
    case onboarding

    var id: String {
        return self.rawValue
    }
}

class WindowFactory {
    static func createWindow(
        width: CGFloat,
        height: CGFloat,
        style: NSWindow.StyleMask = [.titled, .closable],
        view: NSView
    ) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: style,
            backing: .buffered,
            defer: false
        )

        // Disable state restoration for custom windows
        window.isRestorable = false

        // Attach the hosted view directly to the contentView and pin to all edges.
        // This avoids contentLayoutGuide insets (e.g., titlebar) shrinking the effective
        // SwiftUI geometry, which can lead to an initial <100% scale.
        let root = window.contentView ?? NSView(frame: .zero)
        window.contentView = root
        view.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            view.topAnchor.constraint(equalTo: root.topAnchor),
            view.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])

        return window
    }
}

extension NSWindow {
    func configureAsTitlelessWindow(title: String) {
        // Revert to standard macOS window appearance & behavior for reliable dragging.
        self.title = title
        self.titleVisibility = .visible
        self.titlebarAppearsTransparent = false
        self.standardWindowButton(.miniaturizeButton)?.isHidden = false
        self.standardWindowButton(.zoomButton)?.isHidden = false
        // Only draggable via the standard title bar now.
        self.isMovableByWindowBackground = false
    }
}

class BaseWindowController: NSObject, NSWindowDelegate {
    private static var activeWindows: [WindowType: NSWindowController] = [:]
    private let windowType: WindowType
    private weak var windowController: NSWindowController?
    private var eventMonitor: Any?
    private(set) var currentWindow: NSWindow?
    private var suppressedSettingsHeightPersistenceEvents = 0

    init(windowType: WindowType) {
        self.windowType = windowType
        super.init()
    }

    func suppressSettingsHeightPersistence(for events: Int = 3) {
        guard windowType == .settings else { return }
        suppressedSettingsHeightPersistenceEvents = max(suppressedSettingsHeightPersistenceEvents, events)
    }

    func showWindow(width: CGFloat, height: CGFloat, title: String, view: NSView) throws {
        // Check if window of this type already exists
        if let existingController = BaseWindowController.activeWindows[windowType] {
            let usable: Bool = {
                guard let w = existingController.window else { return false }
                return w.isVisible && !w.isMiniaturized
            }()
            if usable {
                if GlobalStore.shared.global.isAdvancedDebugEnabled {
                    _debugStore_baseWindow.addMessage(source: "BaseWindowController", message: "Reusing existing window for type: \(windowType)", group: "Window")
                }
                // Capture reference so focus logic works on reuse
                self.windowController = existingController
                if let win = existingController.window {
                    win.makeKeyAndOrderFront(nil)
                    dismissMenuBarAndFocus(targetWindow: win)
                } else {
                    dismissMenuBarAndFocus(targetWindow: nil)
                }
                return
            }
            if GlobalStore.shared.global.isAdvancedDebugEnabled {
                _debugStore_baseWindow.addMessage(source: "BaseWindowController", message: "Detected stale window controller for type: \(windowType) – recreating", group: "Window")
            }
            // Stale: remove so we recreate below
            BaseWindowController.activeWindows.removeValue(forKey: windowType)
        }

        // Clear any stale direct reference (should normally be cleared in windowWillClose)
        if let wc = self.windowController, (wc.window == nil || wc.window?.isVisible == false) {
            if GlobalStore.shared.global.isAdvancedDebugEnabled {
                _debugStore_baseWindow.addMessage(source: "BaseWindowController", message: "Clearing stale direct windowController reference for type: \(windowType)", group: "Window")
            }
            self.windowController = nil
        }

        let window = WindowFactory.createWindow(
            width: width,
            height: height,
            view: view
        )

        // Enable height-only resizing for the Settings window by:
        // 1. Adding the .resizable style mask
        // 2. Locking min/max width to the initial width
        // 3. Allowing a reasonable vertical range (550...1080 to match SettingsView layout)
        if windowType == .settings {
            window.styleMask.insert(.resizable)
            let fixedWidth = width
            window.minSize = NSSize(width: fixedWidth, height: SettingsWindowMetrics.minHeight)
            window.maxSize = NSSize(width: fixedWidth, height: SettingsWindowMetrics.maxHeight)
            adjustSettingsWindowMaxHeight(for: window)
        }

    if GlobalStore.shared.global.isAdvancedDebugEnabled {
            _debugStore_baseWindow.addMessage(source: "BaseWindowController", message: "Creating new window for type: \(windowType)", group: "Window")
        }

    // Window configuration (title bar, centering, delegate, etc.)

        try configureWindow(window, title: title)

        // Prevent visible flash on an incorrect monitor: start hidden for onboarding until final placement
        if windowType == .onboarding {
            window.alphaValue = 0.0
        }

        let windowController = NSWindowController(window: window)
        self.windowController = windowController
        BaseWindowController.activeWindows[windowType] = windowController

        eventMonitor = onPressEscKeyCloseView(window: window, existingMonitor: eventMonitor)

        windowController.showWindow(nil)
        dismissMenuBarAndFocus(targetWindow: window)

        self.currentWindow = window

        // Finalize onboarding placement and sizing in a single pass, then reveal
        if windowType == .onboarding {
            DispatchQueue.main.async {
                do { try centerWindowOnActiveScreen(window) } catch { /* ignore */ }
                let w = Theme.Window.onboarding.width
                let h = Theme.Window.onboarding.height + 30
                let targetContentSize = NSSize(width: w, height: h)
                let targetFrameSize = window.frameRect(forContentRect: NSRect(origin: .zero, size: targetContentSize)).size
                let center = NSPoint(x: window.frame.midX, y: window.frame.midY)
                let targetOrigin = NSPoint(x: center.x - targetFrameSize.width / 2, y: center.y - targetFrameSize.height / 2)
                window.setFrame(NSRect(origin: targetOrigin, size: targetFrameSize), display: true, animate: false)
                window.alphaValue = 1.0
            }
        }

        // No further adjustments here for onboarding; we finalize placement and sizing below.
    }

    private func configureWindow(_ window: NSWindow, title: String) throws {
        window.configureAsTitlelessWindow(title: title)

        // Set window identifier based on window type for reliable window finding
        switch windowType {
        case .settings:
            window.identifier = Theme.Window.settings.identifier
        case .about:
            window.identifier = Theme.Window.about.identifier
        case .onboarding:
            window.identifier = Theme.Window.onboarding.identifier
        case .error, .preferences:
            // For other window types, use generic identifier
            window.identifier = NSUserInterfaceItemIdentifier("TilesWM\(windowType.rawValue.capitalized)Window")
        }

        // For the Settings window specifically, hide the zoom (green) button to avoid
        // oversized states via standard zoom/fullscreen actions.
        switch windowType {
        case .settings:
            window.standardWindowButton(.zoomButton)?.isHidden = true
            // Keep Settings at default .normal level so it doesn't stay on top of other apps.
            // The overlay uses .mainMenu (level 24) which is already above .normal (level 0),
            // so no flickering occurs when moving Settings in Always Active mode.
            let didRestore = restoreSettingsWindowState(for: window)
            if !didRestore {
                try centerWindowOnScreen(window)
            }
        case .onboarding:
            // Make the onboarding window appear borderless by using a transparent title bar
            // and extending the content view into the title area, while keeping it closable.
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask.insert(.fullSizeContentView)
            window.isMovableByWindowBackground = true
            // Allow resizing but keep the look & focus behavior tailored for onboarding
            window.styleMask.insert(.resizable)
            window.styleMask.remove(.miniaturizable)
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            window.standardWindowButton(.zoomButton)?.isHidden = true
            // Keep default window level so the macOS Accessibility prompt can surface above onboarding
            // Resizable onboarding: allow smaller than the designed base so content can scale down
            let w = Theme.Window.onboarding.width
            let h = Theme.Window.onboarding.height
            // Set initial content size slightly taller than the designed height to guarantee 100% scale
            window.setContentSize(NSSize(width: w, height: h + 80))
            // Allow resizing down to 60% of the designed size for better flexibility
            let minScale: CGFloat = 0.3
            window.minSize = NSSize(width: w * minScale, height: h * minScale)
            window.contentMinSize = NSSize(width: w * minScale, height: h * minScale)
            // Allow generous maximum growth; content will stay centered with whitespace
            let max = NSSize(width: 10000, height: 10000)
            window.maxSize = max
            window.contentMaxSize = max
            try centerWindowOnActiveScreen(window)
        default:
            try centerWindowOnScreen(window)
        }
        window.isReleasedWhenClosed = true
        window.delegate = self
    }

    private func dismissMenuBarAndFocus(targetWindow: NSWindow? = nil) {
        // Dismiss the menu bar extra window
        if let menuItem = NSApp.windows.first(where: { $0.className.contains("MenuBarExtraWindow") }) {
            menuItem.close()
        }

        // Activate app and set focus. Activation may temporarily switch the
        // activationPolicy. For Settings and Onboarding windows we show a Dock icon (.regular)
        // to ensure proper focus and window management. For other windows we stay in .accessory mode.
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async { [windowType] in
            // If the Settings or Onboarding window is visible, keep activation policy at .regular
            // so these important windows can reliably gain focus and show in the Dock.
            let settingsVisible: Bool = {
                if let controller = BaseWindowController.activeWindows[.settings],
                   let win = controller.window {
                    return win.isVisible && !win.isMiniaturized
                }
                return false
            }()

            let onboardingVisible: Bool = {
                if let controller = BaseWindowController.activeWindows[.onboarding],
                   let win = controller.window {
                    return win.isVisible && !win.isMiniaturized
                }
                return false
            }()

            switch windowType {
            case .settings, .onboarding:
                if NSApp.activationPolicy() != .regular {
                    NSApp.setActivationPolicy(.regular)
                }
            default:
                if settingsVisible || onboardingVisible {
                    if NSApp.activationPolicy() != .regular {
                        NSApp.setActivationPolicy(.regular)
                    }
                } else {
                    if NSApp.activationPolicy() != .accessory {
                        NSApp.setActivationPolicy(.accessory)
                    }
                }
            }
        }

        // Ensure the window becomes key and first responder
        if let window = targetWindow ?? windowController?.window {
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(window.contentView)
        }
    }

    func windowWillClose(_ notification: Notification) {
        if windowType == .settings, let window = notification.object as? NSWindow ?? currentWindow {
            persistSettingsWindowGeometry(window, recordHeight: true, recordPosition: true)
        }

        cleanupResources()

        // If the Settings or Onboarding window is closing, check if there are any other
        // windows that require .regular mode. If not, revert to accessory (no Dock icon).
        if windowType == .settings || windowType == .onboarding {
            DispatchQueue.main.async {
                // Check if any Settings or Onboarding windows remain visible
                let hasVisibleRegularWindow = BaseWindowController.activeWindows.contains { type, controller in
                    (type == .settings || type == .onboarding) &&
                    controller.window?.isVisible == true &&
                    controller.window?.isMiniaturized == false
                }

                if !hasVisibleRegularWindow && NSApp.activationPolicy() != .accessory {
                    NSApp.setActivationPolicy(.accessory)
                }
            }
        }
    }

    // Focus handling: forward key status changes so subclasses (e.g., Onboarding) can react.
    func windowDidBecomeKey(_ notification: Notification) {
        windowFocusChanged(isFocused: true)
    }

    func windowDidResignKey(_ notification: Notification) {
        windowFocusChanged(isFocused: false)
    }

    // Overridable hook for subclasses to respond to focus changes.
    // Default implementation does nothing.
    func windowFocusChanged(isFocused: Bool) {
        // no-op by default
    }

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        // Lock width for settings window while allowing height adjustments
        if windowType == .settings {
            // Compute permitted max each time based on screen and hard cap
            let screen = sender.screen ?? NSScreen.main
            let minHeight = SettingsWindowMetrics.minHeight
            var permittedMax = SettingsWindowMetrics.maxHeight
            if let s = screen {
                let menuBar = getMacOsTaskbarHeight(forMonitor: s.localizedName)
                let availableHeight = max(0, s.frame.height - menuBar)
                permittedMax = max(min(availableHeight, SettingsWindowMetrics.maxHeight), minHeight)
            }
            let targetHeight = min(max(frameSize.height, minHeight), permittedMax)
            return NSSize(width: sender.frame.size.width, height: targetHeight)
        }
        return frameSize
    }

    deinit {
        cleanupResources()
    }

    private func restoreSettingsWindowState(for window: NSWindow) -> Bool {
        guard windowType == .settings else { return false }

        let persistedSettings = GlobalStore.shared.settings
        var frame = window.frame
        var didApply = false

        if let storedHeight = persistedSettings.settingsViewHeight {
            let clampedHeight = min(max(CGFloat(storedHeight), SettingsWindowMetrics.minHeight), SettingsWindowMetrics.maxHeight)
            if abs(frame.size.height - clampedHeight) > 0.5 {
                frame.size.height = clampedHeight
                didApply = true
            }
        }

        if let position = persistedSettings.settingsViewPosition {
            var candidate = frame
            candidate.origin = NSPoint(x: position.x, y: position.y)
            if frameIntersectsVisibleScreens(candidate) {
                frame = candidate
                didApply = true
            }
        }

        if didApply {
            window.setFrame(frame, display: false)
        }

        return didApply
    }

    private func frameIntersectsVisibleScreens(_ frame: NSRect) -> Bool {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return false }
        for screen in screens {
            if frame.intersects(screen.visibleFrame) {
                return true
            }
        }
        return false
    }

    private func adjustSettingsWindowMaxHeight(for window: NSWindow) {
        guard windowType == .settings else { return }
        let minHeight = SettingsWindowMetrics.minHeight
        if let screen = window.screen ?? NSScreen.main {
            let menuBar = getMacOsTaskbarHeight(forMonitor: screen.localizedName)
            let availableHeight = max(0, screen.frame.height - menuBar)
            let permittedMax = max(min(availableHeight, SettingsWindowMetrics.maxHeight), minHeight)
            // Apply both frame and content caps to be extra strict
            window.maxSize = NSSize(width: window.maxSize.width, height: permittedMax)
            window.contentMaxSize = NSSize(width: window.contentMaxSize.width, height: permittedMax)
            return
        }
        let permittedMax = SettingsWindowMetrics.maxHeight
        window.maxSize = NSSize(width: window.maxSize.width, height: permittedMax)
        window.contentMaxSize = NSSize(width: window.contentMaxSize.width, height: permittedMax)
    }

    // Ensure the system "zoom" behavior (double-click title bar or menu Zoom)
    // does not exceed our max height for the Settings window.
    func windowWillUseStandardFrame(_ window: NSWindow, defaultFrame newFrame: NSRect) -> NSRect {
        guard windowType == .settings else { return newFrame }
        let minHeight = SettingsWindowMetrics.minHeight
        var permittedMax = SettingsWindowMetrics.maxHeight
        if let s = window.screen ?? NSScreen.main {
            let menuBar = getMacOsTaskbarHeight(forMonitor: s.localizedName)
            let availableHeight = max(0, s.frame.height - menuBar)
            permittedMax = max(min(availableHeight, SettingsWindowMetrics.maxHeight), minHeight)
        }
        var frame = newFrame
        frame.size.width = window.frame.size.width // keep fixed width behavior
        frame.size.height = min(max(newFrame.size.height, minHeight), permittedMax)
        return frame
    }

    func windowDidMove(_ notification: Notification) {
        guard windowType == .settings, let window = notification.object as? NSWindow else { return }
        persistSettingsWindowGeometry(window, recordHeight: false, recordPosition: true)
        adjustSettingsWindowMaxHeight(for: window)
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        guard windowType == .settings, let window = notification.object as? NSWindow else { return }
        persistSettingsWindowGeometry(window, recordHeight: true, recordPosition: true)
        adjustSettingsWindowMaxHeight(for: window)
    }

    func windowDidResize(_ notification: Notification) {
        guard windowType == .settings, let window = notification.object as? NSWindow else { return }
        persistSettingsWindowGeometry(window, recordHeight: true, recordPosition: false)
        adjustSettingsWindowMaxHeight(for: window)
    }

    func windowDidChangeScreen(_ notification: Notification) {
        guard windowType == .settings, let window = notification.object as? NSWindow else { return }
        adjustSettingsWindowMaxHeight(for: window)
    }

    private func persistSettingsWindowGeometry(_ window: NSWindow, recordHeight: Bool, recordPosition: Bool) {
        let frame = window.frame
        if recordHeight {
            if suppressedSettingsHeightPersistenceEvents > 0 {
                suppressedSettingsHeightPersistenceEvents -= 1
            } else {
                GlobalStore.shared.updateSettingsViewHeight(Double(frame.size.height))
            }
        }
        if recordPosition {
            let origin = frame.origin
            let position = SettingsWindowPosition(point: CGPoint(x: origin.x, y: origin.y))
            GlobalStore.shared.updateSettingsViewPosition(position)
        }
    }

    private func cleanupResources() {
        // Remove event monitor if present
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }

        // Remove from active windows registry
        BaseWindowController.activeWindows.removeValue(forKey: windowType)

        // Clear references and reset counters
        windowController = nil
        currentWindow = nil
        suppressedSettingsHeightPersistenceEvents = 0
    }
}

// Common View Modifiers
struct StandardWindowStyle: ViewModifier {
    let width: CGFloat
    let height: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(width: width, height: height)
    }
}

extension View {
    func standardWindowStyle(width: CGFloat, height: CGFloat) -> some View {
        modifier(StandardWindowStyle(width: width, height: height))
    }
}
