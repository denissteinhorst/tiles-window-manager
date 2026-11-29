// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit

func getConnectedScreens() -> [Monitor] {
    return NSScreen.screens.map { screen in
        let frame = screen.frame
        return Monitor(
            device: screen.localizedName,
            totalWidth: frame.width,
            totalHeight: frame.height,
            frameX: frame.minX,
            frameY: frame.minY
        )
    }
}
