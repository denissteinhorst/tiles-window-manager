import AppKit

func setMonitorConnectionState(_ monitors: [Monitor]) -> [Monitor] {
    let connectedScreens = Set(NSScreen.screens.map { $0.localizedName })
    return monitors.map { monitor in
        var updatedMonitor = monitor
        updatedMonitor.isConnected = connectedScreens.contains(monitor.device)
        return updatedMonitor
    }
}
