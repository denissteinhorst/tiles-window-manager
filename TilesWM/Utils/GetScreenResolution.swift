// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit

enum ScreenResolutionError: Error {
    case noMainScreen
    case invalidResolution
    case failedToGetResolution
}

func getScreenResolution() throws -> String {
    guard let screen = NSScreen.main else {
        throw ScreenResolutionError.noMainScreen
    }

    let frame = screen.frame
    guard frame.width > 0, frame.height > 0 else {
        throw ScreenResolutionError.invalidResolution
    }

    return "\(Int(frame.width))x\(Int(frame.height))"
}
