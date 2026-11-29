// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Generates a CPU-rendered PNG payload representing the active accent color indicator used in notifications.
/// Using a bitmap context avoids implicit Metal dependencies that may be triggered by higher-level drawing APIs.
func createAccentColorNotificationIcon(color: NSColor, size: CGFloat = 64) -> Data? {
    let fallbackScale: CGFloat = 2.0
    let effectiveScale: CGFloat = {
        if Thread.isMainThread {
            return NSScreen.main?.backingScaleFactor
                ?? NSScreen.screens.first?.backingScaleFactor
                ?? fallbackScale
        }

        var resolved = fallbackScale
        DispatchQueue.main.sync {
            resolved = NSScreen.main?.backingScaleFactor
                ?? NSScreen.screens.first?.backingScaleFactor
                ?? fallbackScale
        }
        return resolved
    }()

    let pixelSize = max(Int((size * effectiveScale).rounded()), 1)

    guard
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
            data: nil,
            width: pixelSize,
            height: pixelSize,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    else { return nil }

    context.scaleBy(x: effectiveScale, y: effectiveScale)

    // Transparent background
    context.setFillColor(NSColor.clear.cgColor)
    context.fill(CGRect(origin: .zero, size: CGSize(width: size, height: size)))

    let squareSize = size * 0.75
    let offset = (size - squareSize) / 2
    let squareRect = CGRect(x: offset, y: offset, width: squareSize, height: squareSize)
    let cornerRadius = squareSize * 0.15
    let roundedRect = CGPath(
        roundedRect: squareRect,
        cornerWidth: cornerRadius,
        cornerHeight: cornerRadius,
        transform: nil
    )

    context.addPath(roundedRect)
    let fillColor = (color.usingColorSpace(.sRGB) ?? color).cgColor
    context.setFillColor(fillColor)
    context.fillPath()

    context.addPath(roundedRect)
    let strokeColor = (NSColor.black.withAlphaComponent(0.15).usingColorSpace(.sRGB) ?? .black).cgColor
    context.setStrokeColor(strokeColor)
    context.setLineWidth(max(1.0 / effectiveScale, 0.5 / effectiveScale))
    context.strokePath()

    guard let cgImage = context.makeImage() else { return nil }

    guard
        let mutableData = CFDataCreateMutable(nil, 0),
        let destination = CGImageDestinationCreateWithData(
            mutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        )
    else { return nil }

    CGImageDestinationAddImage(destination, cgImage, nil)

    guard CGImageDestinationFinalize(destination) else { return nil }

    return mutableData as Data
}
