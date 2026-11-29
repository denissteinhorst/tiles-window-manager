// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit

func getCurrentMonitor() -> Monitor? {
    let mouseLocation = NSEvent.mouseLocation
    let screens = NSScreen.screens

    for screen in screens {
        if NSPointInRect(mouseLocation, screen.frame) {
            return Monitor(
                device: screen.localizedName,
                totalWidth: screen.frame.width,
                totalHeight: screen.frame.height,
                frameX: screen.frame.minX,
                frameY: screen.frame.minY
            )
        }
    }

    return nil
}
