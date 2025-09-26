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

    // Expose an action to request AX permission and open System Settings from UI
    func requestAccessibilityPermissionAndOpenSettings() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.debugStore.addMessage(
                source: "AccessibilityHelper",
                message: "User requested Accessibility permission + open settings",
                group: "Informal"
            )

            // Trigger the system trust prompt first
            self.requestSystemAccessibility()

            // Then open the Accessibility pane to let the user toggle the switch
            // Small delay lets the system register the app in the list first
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.openAccessibilitySettings()
            }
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
            DispatchQueue.main.async {
                let hasVisibleSettings = NSApp.windows.contains { $0.title == Theme.Window.settings.title && $0.isVisible }
                if !hasVisibleSettings && NSApp.activationPolicy() != .accessory {
                    NSApp.setActivationPolicy(.accessory)
                }
            }
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            let prompted = AXIsProcessTrustedWithOptions(options)

            self.debugStore.addMessage(
                source: "AccessibilityHelper",
                message: "Requested accessibility trust prompt (sandboxed=\(self.isSandboxed()), result=\(prompted))",
                group: "Informal"
            )

            // Do not auto-open System Settings here. Provide a dedicated user action (button)
            // to open the Accessibility pane if needed.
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
