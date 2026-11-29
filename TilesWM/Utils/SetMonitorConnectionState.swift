// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit

func setMonitorConnectionState(_ monitors: [Monitor]) -> [Monitor] {
    let connectedScreens = Set(NSScreen.screens.map { $0.localizedName })
    return monitors.map { monitor in
        var updatedMonitor = monitor
        updatedMonitor.isConnected = connectedScreens.contains(monitor.device)
        return updatedMonitor
    }
}
