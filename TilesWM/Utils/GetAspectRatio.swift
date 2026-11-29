// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation

private struct AspectRatio {
    let ratio: Double
    let display: String

    init(_ width: Int, _ height: Int) {
        self.ratio = Double(width) / Double(height)
        self.display = "\(width):\(height)"
    }
}

private let standardRatios = [
    AspectRatio(2, 1),   // 2.000
    AspectRatio(48, 9),  // 5.333
    AspectRatio(32, 9),  // 3.556
    AspectRatio(32, 10), // 3.200
    AspectRatio(21, 9),  // 2.333
    AspectRatio(20, 9),  // 2.222
    AspectRatio(19, 9),  // 2.111
    AspectRatio(18, 9),  // 2.000 (same as 2:1)
    AspectRatio(17, 9),  // 1.889
    AspectRatio(16, 9),  // 1.778
    AspectRatio(16, 10), // 1.600
    AspectRatio(15, 9),  // 1.667 (same as 5:3)
    AspectRatio(5, 3),   // 1.667
    AspectRatio(3, 2),   // 1.500
    AspectRatio(4, 3),   // 1.333
    AspectRatio(5, 4),   // 1.250
].sorted(by: { $0.ratio > $1.ratio })

func getAspectRatio(width: Double, height: Double) -> String {
    // Handle invalid dimensions
    guard width > 0, height > 0 else { return "0:0" }

    // Calculate actual ratio
    let actualRatio = width / height

    // Find the closest standard ratio
    let closest = standardRatios.min(by: { abs($0.ratio - actualRatio) < abs($1.ratio - actualRatio) })

    // If we found a match, return its display string
    return closest?.display ?? "0:0"
}
