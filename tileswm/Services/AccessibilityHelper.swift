import Foundation
import AppKit

class AccessibilityHelper {
    static let shared = AccessibilityHelper()
    private let globalStore: GlobalStore
    private let debugStore: DebugStore
    private var permissionCheckTimer: Timer?


    private init() {
        self.globalStore = GlobalStore.shared
        self.debugStore = DebugStore.shared
        // Start permission check in background
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.checkInitialAccessibilityPermission()
        }
    }

    private func checkInitialAccessibilityPermission() {
        let hasPermission = AXIsProcessTrusted()

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            self.globalStore.updateAccessibilityPermission(hasPermission)
            self.startPermissionMonitoring()

            if hasPermission {
                self.debugStore.addMessage(
                    source: "AccessibilityHelper",
                    message: "Initial accessibility permission granted",
                    group: "Informal"
                )
                EventTapManager.shared.startEventTap()
            } else {
                self.debugStore.addMessage(
                    source: "AccessibilityHelper",
                    message: "No initial accessibility permission",
                    group: "Informal"
                )
                self.showAccessibilityInstructions()
            }
        }
    }

    private func showAccessibilityInstructions() {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "Accessibility Permission Required"
            alert.informativeText = "TilesWM needs your permission manage Windows for you. Please enable it in System Settings → Privacy & Security → Accessibility → Activate TilesWM ."
            alert.alertStyle = .informational
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Quit and Reopen")

            NSApp.activate(ignoringOtherApps: true)

            let response = alert.runModal()

            if response == .alertFirstButtonReturn {
                self.requestSystemAccessibility()
            } else if response == .alertSecondButtonReturn {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                    restartApplication()
                }
            }
        }
        self.debugStore.addMessage(
            source: "AccessibilityHelper",
            message: "Triggered accessibility permission request",
            group: "Informal"
        )
    }

    private func requestSystemAccessibility() {
        DispatchQueue.global(qos: .userInitiated).async {
            if let settingsUrl = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(settingsUrl)
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true]
                AXIsProcessTrustedWithOptions(options)
            }
        }
    }

    private func startPermissionMonitoring() {
        permissionCheckTimer?.invalidate()

        permissionCheckTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }

            let hasPermission = AXIsProcessTrusted()
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }

                // If permission state changed
                if hasPermission != self.globalStore.global.hasAccessibilityPerm {
                    self.globalStore.updateAccessibilityPermission(hasPermission)

                    if hasPermission {
                        EventTapManager.shared.startEventTap()
                    } else {
                        EventTapManager.shared.stopEventTap()
                    }
                }
            }
        }
    }
}
