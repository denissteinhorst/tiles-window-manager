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
