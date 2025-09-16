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
        // Run permission check immediately on the main thread for instant prompt
        DispatchQueue.main.async { [weak self] in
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
                    message: "No initial accessibility permission — requesting trust prompt",
                    group: "Informal"
                )
                // Trigger the system trust prompt immediately to auto-add the app
                // to the Accessibility list, then open System Settings as fallback.
                self.requestSystemAccessibility()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    if !AXIsProcessTrusted(), let settingsUrl = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(settingsUrl)
                        self.debugStore.addMessage(
                            source: "AccessibilityHelper",
                            message: "Opened System Settings → Accessibility (automatic fallback)",
                            group: "Informal"
                        )
                    }
                }
            }
        }
    }

    // Kept for potential manual invocation from a menu action, but not used during boot.
    private func showAccessibilityInstructions() {
        self.debugStore.addMessage(
            source: "AccessibilityHelper",
            message: "Accessibility instructions were requested",
            group: "Informal"
        )
        if let settingsUrl = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(settingsUrl)
        }
    }

    private func requestSystemAccessibility() {
        // First, trigger the official Accessibility trust prompt. This ensures
        // macOS auto-adds the app to the list so the user can simply toggle it on.
        DispatchQueue.main.async {
            // Bring app to foreground to help System Settings surface the prompt reliably
            NSApp.activate(ignoringOtherApps: true)
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)

            self.debugStore.addMessage(
                source: "AccessibilityHelper",
                message: "Requested accessibility trust prompt",
                group: "Informal"
            )

            // As a fallback, if we are still not trusted shortly after, open System Settings
            // to the Accessibility pane to guide the user.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                if !AXIsProcessTrusted(), let settingsUrl = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(settingsUrl)
                    self.debugStore.addMessage(
                        source: "AccessibilityHelper",
                        message: "Opened System Settings → Accessibility (fallback)",
                        group: "Informal"
                    )
                }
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
