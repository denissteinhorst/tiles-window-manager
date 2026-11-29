// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

/**
  Color(hex: "#2D2D2D")  // For SwiftUI
  NSColor(hexString: "#2D2D2D")  // For AppKit
*/

extension Color {
    init(hex: String) {
        self.init(NSColor(hexString: hex))
    }
}

extension NSColor {
    convenience init(hexString: String, alpha: CGFloat = 1.0) {
        var hex = hexString
        if (hex.hasPrefix("#")) { hex.removeFirst() }
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = CGFloat((int >> 16) & 0xFF) / 255.0
        let g = CGFloat((int >> 8) & 0xFF) / 255.0
        let b = CGFloat(int & 0xFF) / 255.0
        self.init(calibratedRed: r, green: g, blue: b, alpha: alpha)
    }
}
