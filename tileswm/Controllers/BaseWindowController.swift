import SwiftUI
import AppKit
// Debug logging helper
private let _debugStore_baseWindow = DebugStore.shared

enum WindowType: String {
    case about
    case settings
    case preferences
    case error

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

        let viewController = NSViewController()
        viewController.view = view
        window.contentViewController = viewController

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

    init(windowType: WindowType) {
        self.windowType = windowType
        super.init()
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
        // 3. Allowing a reasonable vertical range (500...935 to match SettingsView layout)
        if windowType == .settings {
            window.styleMask.insert(.resizable)
            let fixedWidth = width
            let minHeight: CGFloat = 550
            let maxHeight: CGFloat = 935 // Matches SettingsView .frame maxHeight
            window.minSize = NSSize(width: fixedWidth, height: minHeight)
            window.maxSize = NSSize(width: fixedWidth, height: maxHeight)
        }

    if GlobalStore.shared.global.isAdvancedDebugEnabled {
            _debugStore_baseWindow.addMessage(source: "BaseWindowController", message: "Creating new window for type: \(windowType)", group: "Window")
        }

    // Window configuration (title bar, centering, delegate, etc.)

        try configureWindow(window, title: title)

        let windowController = NSWindowController(window: window)
        self.windowController = windowController
        BaseWindowController.activeWindows[windowType] = windowController

        eventMonitor = onPressEscKeyCloseView(window: window, existingMonitor: eventMonitor)

        windowController.showWindow(nil)
        dismissMenuBarAndFocus(targetWindow: window)

        self.currentWindow = window
    }

    private func configureWindow(_ window: NSWindow, title: String) throws {
        window.configureAsTitlelessWindow(title: title)
        try centerWindowOnScreen(window)
        window.isReleasedWhenClosed = true
        window.delegate = self
    }

    private func dismissMenuBarAndFocus(targetWindow: NSWindow? = nil) {
        // Dismiss the menu bar extra window
        if let menuItem = NSApp.windows.first(where: { $0.className.contains("MenuBarExtraWindow") }) {
            menuItem.close()
        }

        // Activate app and set focus. Activation may temporarily switch the
        // activationPolicy. For all windows EXCEPT the Settings window we keep the
        // accessory (no Dock icon) mode. When showing Settings we intentionally
        // switch to .regular so a Dock icon appears while it is open.
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async { [windowType] in
            switch windowType {
            case .settings:
                if NSApp.activationPolicy() != .regular {
                    NSApp.setActivationPolicy(.regular)
                }
            default:
                if NSApp.activationPolicy() != .accessory {
                    NSApp.setActivationPolicy(.accessory)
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
        cleanupResources()
        // If the Settings window is closing, revert to accessory (no Dock icon)
        // after the close completes. (If in future multiple windows require a
        // Dock icon, this logic could be expanded to check remaining visibles.)
        if windowType == .settings {
            DispatchQueue.main.async {
                if NSApp.activationPolicy() != .accessory {
                    NSApp.setActivationPolicy(.accessory)
                }
            }
        }
    }

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        // Lock width for settings window while allowing height adjustments
        if let controller = windowController, let type = BaseWindowController.activeWindows.first(where: { $0.value === controller })?.key, type == .settings {
            // Clamp height between min/max the window was configured with; keep existing width
            let clampedHeight = min(max(frameSize.height, sender.minSize.height), sender.maxSize.height)
            return NSSize(width: sender.frame.size.width, height: clampedHeight)
        }
        return frameSize
    }

    private func cleanupResources() {
        if let eventMonitor = eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
        BaseWindowController.activeWindows.removeValue(forKey: windowType)
        windowController = nil
    }

    deinit {
        cleanupResources()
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
