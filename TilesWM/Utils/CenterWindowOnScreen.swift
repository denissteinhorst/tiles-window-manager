// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit

enum WindowError: Error {
    case screenNotAvailable
}

func centerWindowOnScreen(_ window: NSWindow) throws {
    guard let screen = NSScreen.main else {
        throw WindowError.screenNotAvailable
    }

    let screenRect = screen.visibleFrame
    let windowRect = window.frame

    let newX = screenRect.midX - windowRect.width / 2
    let newY = screenRect.midY - windowRect.height / 2

    window.setFrameOrigin(NSPoint(x: newX, y: newY))
}

func centerWindowOnActiveScreen(_ window: NSWindow) throws {
    let mouseLocation = NSEvent.mouseLocation
    let screens = NSScreen.screens

    // Prefer the screen whose full frame contains the mouse; fall back to visibleFrame, then nearest by distance
    let targetScreen: NSScreen? = screens.first(where: { $0.frame.contains(mouseLocation) })
        ?? screens.first(where: { $0.visibleFrame.contains(mouseLocation) })
        ?? screens.min(by: { a, b in
            // Compare squared distance from mouse to each screen's center
            let ca = CGPoint(x: a.frame.midX, y: a.frame.midY)
            let cb = CGPoint(x: b.frame.midX, y: b.frame.midY)
            let da = (mouseLocation.x - ca.x) * (mouseLocation.x - ca.x) + (mouseLocation.y - ca.y) * (mouseLocation.y - ca.y)
            let db = (mouseLocation.x - cb.x) * (mouseLocation.x - cb.x) + (mouseLocation.y - cb.y) * (mouseLocation.y - cb.y)
            return da < db
        })

    guard let screen = targetScreen ?? NSScreen.main else {
        throw WindowError.screenNotAvailable
    }

    let visible = screen.visibleFrame
    let windowRect = window.frame

    // Center within visible frame, then clamp so the window remains fully visible
    var targetX = visible.midX - windowRect.width / 2
    var targetY = visible.midY - windowRect.height / 2
    targetX = max(visible.minX, min(targetX, visible.maxX - windowRect.width))
    targetY = max(visible.minY, min(targetY, visible.maxY - windowRect.height))

    window.setFrameOrigin(NSPoint(x: targetX, y: targetY))
}
