import AppKit
import ApplicationServices

// Disables AppKit state restoration to avoid restoration errors on launch
class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldSaveApplicationState(_ app: NSApplication) -> Bool { false }
    func applicationShouldRestoreApplicationState(_ app: NSApplication) -> Bool { false }

    func applicationDidFinishLaunching(_ notification: Notification) {
        enforceAccessoryMode(reason: "didFinishLaunching")
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        // Re-enforce in case the system (e.g., opening certain panels) promoted us.
        enforceAccessoryMode(reason: "didBecomeActive")
    }

    private func enforceAccessoryMode(reason: String) {
        // First attempt classic policy set
        if NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
        }
        // Use legacy Carbon transform as a hard guarantee (some edge cases w/ permission prompts)
    var psn = ProcessSerialNumber(highLongOfPSN: 0, lowLongOfPSN: UInt32(kCurrentProcess))
        let uiElementState = ProcessApplicationTransformState(UInt32(kProcessTransformToUIElementApplication))
        let err = TransformProcessType(&psn, uiElementState)
        #if DEBUG
        if err != 0 {
            print("[DockHide] TransformProcessType error \(err) while enforcing accessory mode (reason=\(reason))")
        } else {
            print("[DockHide] Enforced accessory/UIElement mode (reason=\(reason))")
        }
        #endif
    }
}

// Central helper to keep activation policy accessory
extension NSApplication {
    func activatePreservingAccessory() {
        self.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            if self.activationPolicy() != .accessory {
                self.setActivationPolicy(.accessory)
            }
        }
    }
}
