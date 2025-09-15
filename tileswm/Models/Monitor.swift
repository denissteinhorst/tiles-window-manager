import Foundation
import AppKit

struct Monitor: Codable, Identifiable, Equatable {
    var id: String { device }
    var device: String
    var totalWidth: Double
    var totalHeight: Double
    var tiles: [Tile]
    var isConnected: Bool
    var frameX: Double
    var frameY: Double

    init(device: String, totalWidth: Double, totalHeight: Double, frameX: Double = 0, frameY: Double = 0, tiles: [Tile] = [], isConnected: Bool = true) {
        self.device = device
        self.totalWidth = totalWidth
        self.totalHeight = totalHeight
        self.frameX = frameX
        self.frameY = frameY
        self.tiles = tiles
        self.isConnected = isConnected
    }

    static func createFromNSScreen(_ screen: NSScreen) -> Monitor {
        let frame = screen.frame
        return Monitor(
            device: screen.localizedName,
            totalWidth: frame.width,
            totalHeight: frame.height,
            frameX: frame.minX,
            frameY: frame.minY,  // This ensures we capture the correct Y position
            tiles: [],
            isConnected: true
        )
    }
}
