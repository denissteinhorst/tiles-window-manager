// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit
import SwiftUI

private struct DeactivationOption: Identifiable, CustomStringConvertible, Hashable {
    let key: UtilityKey?
    let description: String

    var id: String { key?.id ?? "none" }

    static let none = DeactivationOption(key: nil, description: LocalizationService.shared.string("settings.input.none"))

    static func option(for key: UtilityKey?) -> DeactivationOption {
        guard let key else { return .none }
        return DeactivationOption(key: key, description: key.displayName)
    }

    static var all: [DeactivationOption] {
        [DeactivationOption.none] + UtilityKey.deactivationCandidates.map { DeactivationOption(key: $0, description: $0.displayName) }
    }
}

struct SettingsInputSection: View {
    @ObservedObject private var globalStore: GlobalStore
    @ObservedObject private var debugStore = DebugStore.shared  // Add this line
    @State private var selectedUtilityKey: UtilityKey
    @State private var selectedDeactivationOption: DeactivationOption
    @State private var isEventTapActive = false
    @State private var debounceTimer: Timer?

    init(globalStore: GlobalStore) {
        self.globalStore = globalStore
        self._selectedUtilityKey = State(initialValue: globalStore.settings.utilityKey)
        self._selectedDeactivationOption = State(initialValue: DeactivationOption.option(for: globalStore.settings.deactivationKey))
        self._isEventTapActive = State(initialValue: globalStore.global.isUtilityKeyPressed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LocalizationService.shared.string("settings.input.title"))
                .font(.system(size: 13, weight: .semibold))

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(LocalizationService.shared.string("settings.input.activation_key"))
                                .font(Theme.Typography.sectionTitle)
                            Spacer()
                            selectBox(
                                title: LocalizationService.shared.string("settings.input.activation_key"),
                                items: UtilityKey.allCases,
                                selectedItem: selectedUtilityKey
                            ) { key in
                                selectedUtilityKey = key
                                globalStore.updateUtilityKey(key)
                            }
                        }

                        Text(activationHelpText)
                            .font(Theme.Typography.sectionBody)
                            .foregroundColor(.gray)
                            .frame(maxWidth: 500, alignment: .leading)
                            .padding(.top, -2)
                    }

                    Divider()
                        .padding(.vertical, 4)

                    if selectedUtilityKey.isAlwaysActive {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(LocalizationService.shared.string("settings.input.deactivation_key"))
                                    .font(Theme.Typography.sectionTitle)
                                Spacer()
                                selectBox(
                                    title: LocalizationService.shared.string("settings.input.deactivation_key"),
                                    items: deactivationOptions,
                                    selectedItem: selectedDeactivationOption
                                ) { option in
                                    selectedDeactivationOption = option
                                    globalStore.updateDeactivationKey(option.key)
                                }
                            }

                            Text(deactivationHelpText)
                                .font(Theme.Typography.sectionBody)
                                .foregroundColor(.gray)
                                .frame(maxWidth: 500, alignment: .leading)
                                .padding(.top, -2)
                        }
                    }

                    if !selectedUtilityKey.isAlwaysActive {
                        // Release Delay
                        HStack(alignment: .top, spacing: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(LocalizationService.shared.string("settings.input.release_delay"))
                                    .font(Theme.Typography.sectionTitle)
                                Text(LocalizationService.shared.string("settings.input.release_delay_help"))
                                    .font(Theme.Typography.sectionBody)
                                    .foregroundColor(.gray)
                                    .frame(maxWidth: 500, alignment: .leading)
                                    .padding(.top, -2)
                            }
                            .frame(maxWidth: 500, alignment: .leading)

                            VStack(spacing: 4) {
                                rangeSlider(
                                    debugStore: debugStore,
                                    value: Binding(
                                        get: { globalStore.debounceDelay },
                                        set: { newValue in
                                            debounceTimer?.invalidate()
                                            globalStore.debounceDelay = newValue
                                            debounceTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: false) { _ in
                                                debugStore.addMessage(
                                                    source: "SettingsInputSection",
                                                    message: "Debounce delay updated to: \(String(format: "%.2f", newValue))",
                                                    group: "Settings"
                                                )
                                            }
                                        }
                                    ),
                                    range: 0...1.0,
                                    step: 0.01,
                                    leadingIcon: "hare.fill",
                                    trailingIcon: "tortoise.fill",
                                    format: "%.2f",
                                    unit: LocalizationService.shared.string("settings.input.seconds")
                                )
                                .frame(width: 250)
                            }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }

                        Divider()
                            .padding(.vertical, 4)

                        // Test Configuration
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(LocalizationService.shared.string("settings.input.test_config"))
                                    .font(Theme.Typography.sectionTitle)
                                Spacer()
                                Text(testStatusText)
                                    .foregroundColor(testStatusColor)
                            }
                            Text(testInstructionText)
                                .font(Theme.Typography.sectionBody)
                                .foregroundColor(.gray)
                                .padding(.top, -2)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .onChange(of: globalStore.settings) { _, newSettings in
            selectedUtilityKey = newSettings.utilityKey
            selectedDeactivationOption = DeactivationOption.option(for: newSettings.deactivationKey)
        }
        .onChange(of: globalStore.global.isUtilityKeyPressed) { _, newValue in
            isEventTapActive = newValue
        }
    }
}

private extension SettingsInputSection {
    var activationHelpText: String {
        if selectedUtilityKey.isAlwaysActive {
            return LocalizationService.shared.string("settings.input.always_active_help")
        }
        return LocalizationService.shared.string("settings.input.utility_key_help")
    }

    var testStatusText: String {
        if selectedUtilityKey.isAlwaysActive {
            return LocalizationService.shared.string("settings.input.test_always_active")
        }
        return isEventTapActive ? LocalizationService.shared.string("settings.input.test_ok") : LocalizationService.shared.string("settings.input.test_waiting")
    }

    var testStatusColor: Color {
        if selectedUtilityKey.isAlwaysActive { return .green }
        return isEventTapActive ? .green : .gray
    }

    var testInstructionText: String {
        if selectedUtilityKey.isAlwaysActive {
            return LocalizationService.shared.string("settings.input.test_drag_instruction")
        }
        return LocalizationService.shared.string("settings.input.test_press_instruction")
    }

    var deactivationOptions: [DeactivationOption] {
        DeactivationOption.all
    }

    var deactivationHelpText: String {
        LocalizationService.shared.string("settings.input.deactivation_help")
    }
}
