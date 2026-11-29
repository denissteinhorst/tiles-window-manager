// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit

// Central ESC handler used by standard app windows (e.g. settings/about).
// Priority requirement: the Profile Editor must always consume ESC first if open.
// Implementation: when editor is open, we DO NOT close this window; we pass the event along
// so the editor's own monitor can handle it. Once the editor closes, next ESC closes this window.
func onPressEscKeyCloseView(window: NSWindow, existingMonitor: Any?) -> Any? {
    if let monitor = existingMonitor {
        NSEvent.removeMonitor(monitor)
    }

    return NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
        guard event.keyCode == 53 else { return event }

        // Only handle ESC for this window if it is currently the key window.
        // This prevents other windows (like Onboarding) from losing priority.
        guard NSApp.keyWindow === window else {
            return event
        }

        // If profile editor window is open OR we're capturing a profile manager shortcut, pass through.
        if ProfileEditorViewController.isRegularWindowOpen
            || EventTapManager.shared.isProfileCyclingShortcutCaptureActive()
            || ProfileListViewController.shared.isProfileNameEditingActive {
            return event // pass through (do not swallow)
        }

        // Otherwise close this window and swallow the event.
        window.close()
        return nil
    }
}
