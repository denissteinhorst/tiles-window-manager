// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

/// OnboardingUtilityKeyBadge renders the configured utility key as keyboard caps for onboarding callouts.
struct OnboardingUtilityKeyBadge: View {
    let key: UtilityKey
    var forWhiteBackground: Bool = false

    private var keyTokens: [String] {
        [key.displayName]
    }

    var body: some View {
        HStack(spacing: 12) {
            ForEach(keyTokens, id: \.self) { token in
                OnboardingKeyboardKeycap(label: token, forWhiteBackground: forWhiteBackground)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LocalizationService.shared.string("onboarding.utility_key_label", keyTokens.joined(separator: " "))))
        .alignmentGuide(.firstTextBaseline) { dimensions in dimensions[VerticalAlignment.center] }
        .alignmentGuide(.lastTextBaseline) { dimensions in dimensions[VerticalAlignment.center] }
    }
}

/// OnboardingKeyboardKeycap mimics a macOS keycap for utility key presentation.
struct OnboardingKeyboardKeycap: View {
    let label: String
    var forWhiteBackground: Bool = false

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(forWhiteBackground ? AnyShapeStyle(Color.white.opacity(0.25)) : AnyShapeStyle(.thinMaterial))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(forWhiteBackground ? Color.white.opacity(0.4) : Color.primary.opacity(0.14), lineWidth: 0.6)
                    )
            )
            .foregroundStyle(forWhiteBackground ? .white : .primary)
            .alignmentGuide(.firstTextBaseline) { dimensions in dimensions[VerticalAlignment.center] }
            .alignmentGuide(.lastTextBaseline) { dimensions in dimensions[VerticalAlignment.center] }
    }
}
