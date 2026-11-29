// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import AppKit

struct Monitor: Codable, Identifiable, Equatable {
    let id: UUID
    var device: String
    var totalWidth: Double
    var totalHeight: Double
    var tiles: [Tile]
    var isConnected: Bool
    var frameX: Double
    var frameY: Double

    init(id: UUID = UUID(), device: String, totalWidth: Double, totalHeight: Double, frameX: Double = 0, frameY: Double = 0, tiles: [Tile] = [], isConnected: Bool = true) {
        self.id = id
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
            id: UUID(),
            device: screen.localizedName,
            totalWidth: frame.width,
            totalHeight: frame.height,
            frameX: frame.minX,
            frameY: frame.minY,  // This ensures we capture the correct Y position
            tiles: [],
            isConnected: true
        )
    }

    enum CodingKeys: String, CodingKey {
        case id
        case device
        case totalWidth
        case totalHeight
        case tiles
        case isConnected
        case frameX
        case frameY
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.device = try container.decode(String.self, forKey: .device)
        self.totalWidth = try container.decode(Double.self, forKey: .totalWidth)
        self.totalHeight = try container.decode(Double.self, forKey: .totalHeight)
        self.tiles = try container.decodeIfPresent([Tile].self, forKey: .tiles) ?? []
        self.isConnected = try container.decodeIfPresent(Bool.self, forKey: .isConnected) ?? true
        self.frameX = try container.decodeIfPresent(Double.self, forKey: .frameX) ?? 0
        self.frameY = try container.decodeIfPresent(Double.self, forKey: .frameY) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(device, forKey: .device)
        try container.encode(totalWidth, forKey: .totalWidth)
        try container.encode(totalHeight, forKey: .totalHeight)
        try container.encode(tiles, forKey: .tiles)
        try container.encode(isConnected, forKey: .isConnected)
        try container.encode(frameX, forKey: .frameX)
        try container.encode(frameY, forKey: .frameY)
    }
}
