// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

struct SettingsColorPreferenceSection: View {
    @ObservedObject var profileController: ProfileListViewController
    @State private var selectedPreference: AccentColorPreference = .system
    @State private var overlayOpacity: Double = 0.25
    @State private var tileOverlayOpacity: Double = 0.25
    @ObservedObject private var globalStore = GlobalStore.shared
    @ObservedObject private var debugStore = DebugStore.shared

    private var activeProfile: Profile? {
        if let id = profileController.activeProfileId {
            return profileController.profiles.first(where: { $0.id == id })
        }
        return profileController.profiles.first(where: { $0.isActive })
    }

    private func commitPreference(_ newPref: AccentColorPreference) {
        guard globalStore.settings.accentColorPreference != newPref else { return }
        selectedPreference = newPref
        globalStore.updateAccentColorPreference(newPref)
    }

    private func commitOverlayOpacity(_ newValue: Double) {
        let clamped = min(max(newValue, 0.0), 1.0)
        guard var profile = activeProfile else { return }
        if abs(profile.overlayOpacity - clamped) > 0.0001 {
            profile.overlayOpacity = clamped
            profileController.updateProfile(profile)
            debugStore.addMessage(
                source: "SettingsColorPreferenceSection",
                message: String(format: "Overlay opacity updated to %.2f", clamped),
                group: "Settings"
            )
        }
    }

    private func commitTileOverlayOpacity(_ newValue: Double) {
        let clamped = min(max(newValue, 0.0), 1.0)
        guard var profile = activeProfile else { return }
        if abs(profile.tileOverlayOpacity - clamped) > 0.0001 {
            profile.tileOverlayOpacity = clamped
            profileController.updateProfile(profile)
            debugStore.addMessage(
                source: "SettingsColorPreferenceSection",
                message: String(format: "Tile overlay opacity updated to %.2f", clamped),
                group: "Settings"
            )
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LocalizationService.shared.string("settings.color.title"))
                .font(.system(size: 13, weight: .semibold))

            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(LocalizationService.shared.string("settings.color.accent"))
                                .font(Theme.Typography.sectionTitle)
                            Spacer()
                            selectBox(
                                title: LocalizationService.shared.string("settings.color.preference"),
                                items: AccentColorPreference.allCases,
                                selectedItem: selectedPreference
                            ) { newPref in
                                selectedPreference = newPref
                                commitPreference(newPref)
                            }
                            .frame(width: 220)
                        }

                        Text(LocalizationService.shared.string("settings.color.help"))
                            .font(Theme.Typography.sectionBody)
                            .foregroundColor(.gray)
                            .frame(maxWidth: 500, alignment: .leading)
                            .padding(.top, -2)
                    }

                    Divider()
                        .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .top, spacing: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(LocalizationService.shared.string("settings.color.overlay_brightness"))
                                    .font(Theme.Typography.sectionTitle)
                                Text(LocalizationService.shared.string("settings.color.overlay_brightness_help"))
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
                                        get: { overlayOpacity },
                                        set: { val in
                                            overlayOpacity = val
                                            commitOverlayOpacity(val)
                                        }
                                    ),
                                    range: 0...1.0,
                                    step: 0.01,
                                    leadingIcon: "circle.dotted",
                                    trailingIcon: "circle.inset.filled",
                                    format: "%.2f",
                                    unit: LocalizationService.shared.string("settings.color.percent")
                                )
                                .frame(width: 250)
                            }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }

                        HStack(alignment: .top, spacing: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(LocalizationService.shared.string("settings.color.tile_opacity"))
                                    .font(Theme.Typography.sectionTitle)
                                Text(LocalizationService.shared.string("settings.color.tile_opacity_help"))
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
                                        get: { tileOverlayOpacity },
                                        set: { val in
                                            tileOverlayOpacity = val
                                            commitTileOverlayOpacity(val)
                                        }
                                    ),
                                    range: 0.05...1.0,
                                    step: 0.01,
                                    leadingIcon: "circle.dotted",
                                    trailingIcon: "circle.inset.filled",
                                    format: "%.2f",
                                    unit: LocalizationService.shared.string("settings.color.percent")
                                )
                                .frame(width: 250)
                            }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .onAppear {
            selectedPreference = globalStore.settings.accentColorPreference
            if let profile = activeProfile {
                overlayOpacity = profile.overlayOpacity
                tileOverlayOpacity = profile.tileOverlayOpacity
            }
        }
        .onChange(of: profileController.profiles) { _, _ in
            if let profile = activeProfile {
                if abs(overlayOpacity - profile.overlayOpacity) > 0.0001 {
                    overlayOpacity = profile.overlayOpacity
                }
                if abs(tileOverlayOpacity - profile.tileOverlayOpacity) > 0.0001 {
                    tileOverlayOpacity = profile.tileOverlayOpacity
                }
            }
        }
        .onReceive(globalStore.$settings) { settings in
            if selectedPreference != settings.accentColorPreference {
                selectedPreference = settings.accentColorPreference
            }
        }
        // Respond instantly to global reset triggered in SettingsView
        .onReceive(NotificationCenter.default.publisher(for: .resetColorPreferences)) { _ in
            // Disable implicit animations to avoid flicker
            withAnimation(.none) {
                selectedPreference = .system
                overlayOpacity = 0.33
                tileOverlayOpacity = 0.15
            }
            // Forcefully persist even if values appear unchanged due to threshold logic
            forcePersistReset()
        }
    }
}

// MARK: - Forced Reset Persistence Helpers
private extension SettingsColorPreferenceSection {
    func forcePersistReset() {
        globalStore.updateAccentColorPreference(.system)
        if let profile = activeProfile {
            var modified = profile
            var changed = false
            if abs(modified.overlayOpacity - 0.25) > 0.000001 { modified.overlayOpacity = 0.25; changed = true }
            if abs(modified.tileOverlayOpacity - 0.25) > 0.000001 { modified.tileOverlayOpacity = 0.25; changed = true }
            if changed {
                profileController.updateProfile(modified)
                debugStore.addMessage(
                    source: "SettingsColorPreferenceSection",
                    message: "Forced reset persisted: accentColorPreference=system overlayOpacity=0.25 tileOverlayOpacity=0.25",
                    group: "Settings"
                )
            }
        }
    }
}
