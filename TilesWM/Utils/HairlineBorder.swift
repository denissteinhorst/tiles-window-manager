// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

struct HairlineBorder: ViewModifier {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        let lineWidth = max(1.0 / scale, 0.5)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return content
            .background(
                VisualEffectView(material: material, blendingMode: blendingMode)
                    .clipShape(shape)
            )
            .overlay(
                shape
                    .stroke(Color(NSColor.separatorColor).opacity(0.4), lineWidth: lineWidth)
            )
    }
}

extension View {
    func hairlineBorder(
        material: NSVisualEffectView.Material = .contentBackground,
        blendingMode: NSVisualEffectView.BlendingMode = .withinWindow,
        cornerRadius: CGFloat = 8
    ) -> some View {
        modifier(HairlineBorder(material: material, blendingMode: blendingMode, cornerRadius: cornerRadius))
    }
}
