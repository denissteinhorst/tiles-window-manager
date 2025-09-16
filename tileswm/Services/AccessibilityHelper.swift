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
                // to the Accessibility list. Do not open System Settings automatically.
                self.requestSystemAccessibility()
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
            let prompted = AXIsProcessTrustedWithOptions(options)

            self.debugStore.addMessage(
                source: "AccessibilityHelper",
                message: "Requested accessibility trust prompt (sandboxed=\(self.isSandboxed()), result=\(prompted))",
                group: "Informal"
            )

            // In sandboxed apps, the XPC agent that shows the inline prompt can be blocked
            // by the sandbox. If we didn't get trust and the app remains unlisted, open
            // System Settings to the Accessibility pane as a fallback.
            if self.isSandboxed() && !AXIsProcessTrusted() {
                self.openAccessibilitySettings()
            }
        }
    }

    private func openAccessibilitySettings() {
        if let settingsUrl = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(settingsUrl)
            self.debugStore.addMessage(
                source: "AccessibilityHelper",
                message: "Opened System Settings Privacy > Accessibility",
                group: "Informal"
            )
        }
    }

    private func isSandboxed() -> Bool {
        // Presence of this environment variable indicates App Sandbox
        return ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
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
