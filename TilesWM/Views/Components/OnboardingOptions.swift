// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

/// OnboardingOptions hosts the divider, animation toggle, suppression toggle, and skip button.
struct OnboardingOptions: View {
    @Binding var disableAnimations: Bool
    @Binding var doNotShowAgain: Bool
    let onSkip: () -> Void

    @ObservedObject private var localizationService = LocalizationService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
                .opacity(0.35)
                .padding(.horizontal, 40)
                .padding(.top, 6)
                .padding(.bottom, 24)

            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $disableAnimations) {
                        Text(localizationService.string("onboarding.disable_animations"))
                    }
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .padding(.bottom, 4)

                    HStack(alignment: .center, spacing: 10) {
                        Toggle(isOn: $doNotShowAgain) {
                            Text(localizationService.string("onboarding.do_not_show_again"))
                        }
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13))

                        Text("|")
                            .foregroundStyle(.secondary)

                        Text(localizationService.string("onboarding.settings_hint"))
                            .font(.system(size: 10))
                            .padding(.top, 2)
                            .foregroundColor(.secondary)
                    }
                }
                .tint(Color.secondary.opacity(0.6))
                .padding(.horizontal, 40)

                Spacer()

                Button(localizationService.string("onboarding.skip_button")) {
                    onSkip()
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color.gray.opacity(0.15))
                .cornerRadius(20)
                .foregroundColor(.primary)
                .help("Skip the onboarding for now")
                .padding(.trailing, 40)
            }
        }
        .padding(.bottom, 30)
    }
}
