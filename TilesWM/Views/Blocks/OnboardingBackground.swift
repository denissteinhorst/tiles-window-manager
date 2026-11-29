// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

/// OnboardingBackground renders the gradient and glow backdrop for the onboarding window.
struct OnboardingBackground: View {
    let accent: Color
    let isFocused: Bool
    let disableAnimations: Bool

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let height = max(proxy.size.height, 1)

            let gradient = backgroundGradient

            gradient
                .overlay(
                    ZStack {
                        if isFocused && !disableAnimations {
                            Circle()
                                .fill(accent.opacity(0.18))
                                .frame(width: max(width * 0.6, 360))
                                .blur(radius: 70)
                                .offset(x: width * 0.35, y: -height * 0.25)

                            Circle()
                                .fill(accent.opacity(0.12))
                                .frame(width: max(width * 0.7, 420))
                                .blur(radius: 90)
                                .offset(x: -width * 0.4, y: height * 0.45)

                            Circle()
                                .fill(Color.white.opacity(0.12))
                                .frame(width: 260)
                                .blur(radius: 40)
                                .offset(x: -width * 0.25, y: -height * 0.35)
                        }
                    }
                )
                .ignoresSafeArea()
        }
    }

    private var backgroundGradient: LinearGradient {
        if isFocused {
            return LinearGradient(
                colors: [Color(nsColor: .windowBackgroundColor), accent.opacity(0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            let color = Color(nsColor: .windowBackgroundColor)
            return LinearGradient(colors: [color, color], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}
