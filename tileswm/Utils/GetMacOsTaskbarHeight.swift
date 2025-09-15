import AppKit

func getMacOsTaskbarHeight(forMonitor monitorName: String? = nil) -> CGFloat {
    // If no monitor specified, use main screen
    if monitorName == nil {
        let screenFrame = NSScreen.main!.frame
        let visibleFrame = NSScreen.main!.visibleFrame
        return screenFrame.height - visibleFrame.height
    }

    // Find the specific screen by name
    if let screen = NSScreen.screens.first(where: { $0.localizedName == monitorName }) {
        return screen.frame.height - screen.visibleFrame.height
    }

    // Fallback to main screen if monitor not found
    let screenFrame = NSScreen.main!.frame
    let visibleFrame = NSScreen.main!.visibleFrame
    return screenFrame.height - visibleFrame.height
}
