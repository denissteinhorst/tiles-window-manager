// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

/// OnboardingScaler keeps the onboarding content at its designed size while scaling down when space shrinks.
struct OnboardingScaler<Content: View>: View {
    let accent: Color
    let disableAnimations: Bool
    let reduceMotion: Bool
    @ViewBuilder var content: () -> Content

    @State private var displayScale: CGFloat = 1.0
    @State private var showHUD: Bool = false
    @State private var hudHideWorkItem: DispatchWorkItem?
    @State private var hasInitializedSize: Bool = false

    private var baseWidth: CGFloat { Theme.Window.onboarding.width }
    private var baseHeight: CGFloat { Theme.Window.onboarding.height }

    var body: some View {
        GeometryReader { proxy in
            let computedScale = scale(for: proxy.size)

            content()
                .frame(width: baseWidth, height: baseHeight, alignment: .center)
                .scaleEffect(computedScale, anchor: .center)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .center)
                .onAppear {
                    displayScale = computedScale
                }
                .onChange(of: proxy.size) { _, newSize in
                    handleSizeChange(newSize)
                }
        }
        .overlay(alignment: .center) {
            if showHUD {
                OnboardingScaleHUD(scale: displayScale, accent: accent)
                    .transition(.opacity)
            }
        }
        .onDisappear {
            hudHideWorkItem?.cancel()
            hudHideWorkItem = nil
        }
    }

    private func scale(for size: CGSize) -> CGFloat {
        let sx = max(0.01, size.width / max(1, baseWidth))
        let sy = max(0.01, size.height / max(1, baseHeight))
        return min(min(sx, sy), 1.0)
    }

    private func handleSizeChange(_ newSize: CGSize) {
        displayScale = scale(for: newSize)

        if !hasInitializedSize {
            hasInitializedSize = true
            return
        }

        if reduceMotion || disableAnimations {
            showHUD = true
        } else {
            withAnimation(.easeInOut(duration: 0.15)) {
                showHUD = true
            }
        }

        hudHideWorkItem?.cancel()
        let work = DispatchWorkItem { [reduceMotion, disableAnimations] in
            if reduceMotion || disableAnimations {
                showHUD = false
            } else {
                withAnimation(.easeInOut(duration: 0.3)) {
                    showHUD = false
                }
            }
        }
        hudHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }
}
