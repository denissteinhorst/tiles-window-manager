// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

/// OnboardingScaleHUD shows the current scaled percentage during window resizing.
struct OnboardingScaleHUD: View {
    let scale: CGFloat
    let accent: Color

    private var percentText: String {
        let percent = Int((scale * 100).rounded())
        return "\(percent)%"
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 12, weight: .semibold))
            Text(percentText)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(.regularMaterial)
        )
        .overlay(
            Capsule()
                .stroke(accent.opacity(0.25), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.18), radius: 18, x: 0, y: 10)
        .allowsHitTesting(false)
    }
}
