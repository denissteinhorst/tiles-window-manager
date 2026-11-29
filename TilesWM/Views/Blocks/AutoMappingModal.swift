// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

struct AutoMappingModal: View {
    var onGenerate: () -> Void
    var onCancel: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .edgesIgnoringSafeArea(.all)
            // Card-style content similar to SettingsDebugModal
            VStack(spacing: 20) {
                Image(systemName: "rectangle.3.offgrid")
                    .font(.system(size: 40))
                    .foregroundColor(ColorStore.shared.accentColor)

                Text(LocalizationService.shared.string("auto_mapping.title"))
                    .font(.headline)

                Text(LocalizationService.shared.string("auto_mapping.description"))
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)

                VStack(spacing: 8) {
                    Button {
                        onGenerate()
                    } label: {
                        Text(LocalizationService.shared.string("auto_mapping.generate"))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ColorStore.shared.accentColor)
                    .controlSize(.large)
                    .keyboardShortcut(.return, modifiers: [])

                    Button {
                        onCancel()
                    } label: {
                        Text(LocalizationService.shared.string("common.buttons.cancel"))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .keyboardShortcut(.escape, modifiers: [])
                }

                Divider()

                Text(LocalizationService.shared.string("auto_mapping.note"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            .padding(.horizontal, 24)
            .padding(.top, 32)
            .padding(.bottom, 24)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(NSColor.windowBackgroundColor))
                    .shadow(color: Color.black.opacity(0.2), radius: 10)
            )
            .frame(width: 400)
    }
    }
}
