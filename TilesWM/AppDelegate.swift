// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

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
        // Ensure accessory mode on launch (no Dock icon) – will be overridden
        // temporarily when Settings window is shown.
        ensureAccessoryModeIfNoSettingsWindow()
        // Warm up notification handling early so permission prompts, if any, are coherent.
        _ = NotificationService.shared
        // Initialize status bar UI
        _ = StatusBarController.shared
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Place any explicit teardown here if needed later (timers, observers, etc.)
    }

    private func ensureAccessoryModeIfNoSettingsWindow() {
        let hasVisibleSettings = NSApp.windows.contains { $0.title == Theme.Window.settings.title && $0.isVisible }
        if !hasVisibleSettings && NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}

// Convenience to foreground the app without ever escaping accessory mode.
extension NSApplication {
    func activatePreservingAccessory() {
        activate(ignoringOtherApps: true)
        // No policy flipping back & forth; only correct if it somehow changed.
        // Only force accessory if Settings window not visible
        let hasVisibleSettings = windows.contains { $0.title == Theme.Window.settings.title && $0.isVisible }
        if !hasVisibleSettings && activationPolicy() != .accessory {
            setActivationPolicy(.accessory)
        }
    }
}
