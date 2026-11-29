// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

struct SettingsLanguageSection: View {
    @ObservedObject private var globalStore: GlobalStore = .shared
    @ObservedObject private var localizationService: LocalizationService = .shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LocalizationService.shared.string("settings.language.title"))
                .font(.system(size: 13, weight: .semibold))

            GroupBox {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(LocalizationService.shared.string("settings.language.label"))
                            .font(Theme.Typography.sectionTitle)
                        Spacer()
                        selectBox(
                            title: LocalizationService.shared.string("settings.language.label"),
                            items: Language.allCases,
                            selectedItem: localizationService.currentLanguage
                        ) { language in
                            globalStore.updateLanguage(language)
                        }
                    }

                    Text(LocalizationService.shared.string("settings.language.help"))
                        .font(Theme.Typography.sectionBody)
                        .foregroundColor(.gray)
                        .frame(maxWidth: 500, alignment: .leading)
                        .padding(.top, -2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
    }
}
