// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit

/// Returns ONLY the menu bar height for the specified monitor (excludes Dock size).
/// Historically this function returned the combined (menu bar + dock) delta between
/// `frame.height - visibleFrame.height`, which caused vertical coordinate offsets when
/// the Dock was visible (editor content appeared "shifted up"). We intentionally scope
/// this now to the menu bar so editor & runtime coordinates remain stable regardless of
/// Dock auto-hide state or position.
///
/// Calculation approach:
/// - Menu bar occupies the delta at the TOP edge: `screen.frame.maxY - screen.visibleFrame.maxY`.
/// - Dock affects either bottom (height) or side (width); we ignore it so the editor can
///   overlap the Dock region for accurate tile placement.
/// - On secondary monitors (normally no menu bar) this resolves to 0.
func getMacOsTaskbarHeight(forMonitor monitorName: String? = nil) -> CGFloat {
    let targetScreen: NSScreen? = {
        if let name = monitorName {
            return NSScreen.screens.first { $0.localizedName == name }
        }
        return NSScreen.main
    }()

    guard let screen = targetScreen else { return 0 }

    // Menu bar height: difference at the TOP edge only
    let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
    return max(0, menuBarHeight)
}

/// Convenience helpers (not currently used elsewhere) to expose dock metrics if needed later.
/// Left here for potential future layout logic without altering existing API surface.
extension NSScreen {
    /// Height of bottom Dock if positioned at bottom; 0 otherwise.
    var tileswm_dockBottomHeight: CGFloat { max(0, visibleFrame.minY - frame.minY) }
    /// Width of left Dock if positioned left; 0 otherwise.
    var tileswm_dockLeftWidth: CGFloat { max(0, visibleFrame.minX - frame.minX) }
    /// Width of right Dock if positioned right; 0 otherwise.
    var tileswm_dockRightWidth: CGFloat { max(0, frame.maxX - visibleFrame.maxX) }
}
