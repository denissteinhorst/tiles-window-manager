import AppKit

/// Minimal AppDelegate for a pure menu bar (tray) application.
/// The app is already declared as an agent (LSUIElement=true) in Info.plist, so
/// we avoid any manual process transforms or repeated activationPolicy toggling.
/// This prevents the flicker / duplicate launch artefacts you observed.
class AppDelegate: NSObject, NSApplicationDelegate {

    // Disable state restoration explicitly (not useful for a menu bar utility)
    func applicationShouldSaveApplicationState(_ app: NSApplication) -> Bool { false }
    func applicationShouldRestoreApplicationState(_ app: NSApplication) -> Bool { false }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // As a safety net, ensure we're in accessory mode only once.
        ensureAccessoryMode()
        // Initialize status bar UI
        _ = StatusBarController.shared
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Place any explicit teardown here if needed later (timers, observers, etc.)
    }

    private func ensureAccessoryMode() {
        // With LSUIElement this should already be true, but guard just in case.
        if NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}

// Convenience to foreground the app without ever escaping accessory mode.
extension NSApplication {
    func activatePreservingAccessory() {
        activate(ignoringOtherApps: true)
        // No policy flipping back & forth; only correct if it somehow changed.
        if activationPolicy() != .accessory {
            setActivationPolicy(.accessory)
        }
    }
}
