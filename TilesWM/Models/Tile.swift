// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation

struct Tile: Codable, Equatable, Identifiable {
  let id: UUID
  var startX: Double
  var startY: Double
  var endX: Double
  var endY: Double
  var zIndex: Int
  var size: String

  init(id: UUID = UUID(), startX: Double, startY: Double, endX: Double, endY: Double, zIndex: Int = 0, size: String = "0x0 (0:0)") {
    self.id = id
    self.startX = startX
    self.startY = startY
    self.endX = endX
    self.endY = endY
    self.zIndex = zIndex
    self.size = size
  }
}
