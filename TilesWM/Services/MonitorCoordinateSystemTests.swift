// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

// Minimal smoke tests for MonitorCoordinateSystem conversions (to be integrated into XCTest target in Xcode)
import Foundation
import AppKit

func _monitorCoordinateSystem_selfTest() {
    // Ensure we can build a cache and convert a roundtrip on the main display
    let mgr = MonitorManager.shared
    guard let primary = mgr.monitors.first else { return }
    let p = CGPoint(x: 10, y: 20)
    let g = primary.localToGlobal(p)
    let back = primary.globalToLocal(g)
    assert(abs(back.x - p.x) < 0.5 && abs(back.y - p.y) < 0.5, "Roundtrip failed for primary monitor")
}
