// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

/// OnboardingHeroBanner displays the welcome copy, language selector, and hero icon for onboarding.
struct OnboardingHeroBanner: View {
    let accent: Color
    let language: Language
    let onLanguageChange: (Language) -> Void
    let onHeroIconTapped: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var heroBackgroundColor: Color {
        colorScheme == .dark ? Color(white: 0.15) : Color.white
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(LocalizationService.shared.string("onboarding.welcome_title"))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .padding(.top, 22)
                    .padding(.leading, 28)

                Text(LocalizationService.shared.string("onboarding.welcome_subtitle"))
                    .font(.system(size: 14, weight: .light))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .padding(.leading, 28)

                OnboardingLangSwitch(
                    accent: accent,
                    selectedLanguage: language,
                    onSelect: onLanguageChange
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)

            heroIcon
                .frame(width: 154, height: 154)
                .padding(32)
        }
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(heroBackgroundColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(accent.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: accent.opacity(0.12), radius: 18, x: 0, y: 12)
        .padding(.top, 12)
        .padding(.horizontal, 36)
        .padding(.bottom, 0)
    }

    private var heroIcon: some View {
        let iconName = colorScheme == .dark ? "TilesWmAppIcon_dark" : "TilesWmAppIcon_light"
        let icon: NSImage = NSImage(named: iconName)
            ?? NSImage(named: "TilesWmAppIcon")
            ?? NSApplication.shared.applicationIconImage
            ?? NSImage(size: NSSize(width: 256, height: 256))

        return Image(nsImage: icon)
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
            // - skips the whole onboarding flow to reveal the final state
            // .onTapGesture {
            //     onHeroIconTapped()
            // }
            // .onHoverShowPointer()
    }
}
