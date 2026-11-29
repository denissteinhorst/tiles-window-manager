// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

/// OnboardingLangSwitch renders the language picker segment within the onboarding hero banner.
struct OnboardingLangSwitch: View {
    let accent: Color
    let selectedLanguage: Language
    let onSelect: (Language) -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(LocalizationService.shared.string("onboarding.language_picker_title"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)

                Text(LocalizationService.shared.string("onboarding.language_picker_subtitle"))
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)

            selectBox(
                title: LocalizationService.shared.string("settings.language.title"),
                items: Language.allCases,
                selectedItem: selectedLanguage
            ) { language in
                onSelect(language)
            }
            .frame(minWidth: 180, alignment: .trailing)
            .padding(.trailing, 18)
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(accent.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(accent.opacity(0.2), lineWidth: 0.5)
        )
        .padding(.leading, 24)
        .padding(.trailing, 22)
        .padding(.top, 22)
    }
}
