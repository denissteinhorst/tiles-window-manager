// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

struct SettingsDebugSection: View {
    @ObservedObject private var globalStore: GlobalStore
    // Observe color store so toggle reflects live accent changes (including system accent)
    @ObservedObject private var colorStore = ColorStore.shared
    // Basic debugging flag is persisted in Global (isBasicDebugEnabled) so that the
    // Debug tab visibility survives restarts.
    @State private var basicDebugEnabled: Bool = false

    init(globalStore: GlobalStore) {
        self.globalStore = globalStore
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LocalizationService.shared.string("settings.debug.title"))
                .font(.system(size: 13, weight: .semibold))

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .center) {
                            Text(LocalizationService.shared.string("settings.debug.basic"))
                                .font(Theme.Typography.sectionTitle)
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { globalStore.global.isBasicDebugEnabled ?? false },
                                set: { newValue in
                                    basicDebugEnabled = newValue
                                    globalStore.updateBasicDebugEnabled(newValue)
                                }
                            ))
                            .toggleStyle(SwitchToggleStyle())
                            .labelsHidden()
                            .onChange(of: basicDebugEnabled) { _, newVal in
                                if !newVal && globalStore.global.isAdvancedDebugEnabled {
                                    globalStore.updateDebugState(false)
                                }
                            }
                        }
                        Text(LocalizationService.shared.string("settings.debug.basic_help"))
                            .font(Theme.Typography.sectionBody)
                            .foregroundColor(.gray)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 500, alignment: .leading)
                    }

                    if basicDebugEnabled || (globalStore.global.isBasicDebugEnabled ?? false) {
                        Divider()
                            .padding(.vertical, 4)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .center) {
                                Text(LocalizationService.shared.string("settings.debug.advanced"))
                                    .font(Theme.Typography.sectionTitle)
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { globalStore.global.isAdvancedDebugEnabled },
                                    set: { newValue in
                                        globalStore.updateDebugState(newValue)
                                    }
                                ))
                                .toggleStyle(SwitchToggleStyle())
                                .tint(.red)
                                .accentColor(.red)
                                .labelsHidden()
                            }
                            Text(LocalizationService.shared.string("settings.debug.advanced_help"))
                                .font(Theme.Typography.sectionBody)
                                .foregroundColor(.gray)
                                .frame(maxWidth: 500, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, -8)

                            Divider()
                                .padding(.vertical, 4)

                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.yellow)
                                Text(LocalizationService.shared.string("settings.debug.warning"))
                                    .font(Theme.Typography.sectionBody)
                                    .foregroundColor(.gray)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: 500, alignment: .leading)
                                    .padding(.top, -2)
                            }
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
            .frame(maxWidth: .infinity)
        }
        .animation(.default, value: basicDebugEnabled)
        .padding(.horizontal, 16)
        .onAppear {
            basicDebugEnabled = globalStore.global.isBasicDebugEnabled ?? false
            if !(globalStore.global.isBasicDebugEnabled ?? false) && globalStore.global.isAdvancedDebugEnabled {
                globalStore.updateDebugState(false)
            }
        }
    }
}
