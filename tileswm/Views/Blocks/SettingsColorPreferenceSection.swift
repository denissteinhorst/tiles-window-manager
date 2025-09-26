import SwiftUI

struct SettingsColorPreferenceSection: View {
    @ObservedObject var profileController: ProfileListViewController
    @State private var selectedPreference: AccentColorPreference = .system
    @State private var overlayOpacity: Double = 0.25
    @State private var tileOverlayOpacity: Double = 0.25
    @ObservedObject private var colorStore = ColorStore.shared
    @ObservedObject private var debugStore = DebugStore.shared

    private var activeProfile: Profile? {
        if let id = profileController.activeProfileId {
            return profileController.profiles.first(where: { $0.id == id })
        }
        return profileController.profiles.first(where: { $0.isActive })
    }

    private func commitPreference(_ newPref: AccentColorPreference) {
        guard var profile = activeProfile else { return }
        if profile.accentColorPreference != newPref {
            profile.accentColorPreference = newPref
            profileController.updateProfile(profile)
            colorStore.updateAccentColor(for: newPref)
            debugStore.addMessage(
                source: "SettingsColorPreferenceSection",
                message: "Accent color preference changed to: \(newPref.rawValue)",
                group: "Settings"
            )
        }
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
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center) {
                    Text("🟢Color Preference")
                        .font(.headline)
                    Spacer()
                    Picker("🟢Color Preference", selection: $selectedPreference) {
                        ForEach(AccentColorPreference.allCases) { pref in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(pref == .system ? Color(NSColor.controlAccentColor) : pref.color)
                                    .frame(width: 10, height: 10)
                                Text(pref.description)
                            }
                            .tag(pref)
                        }
                    }
                    .labelsHidden()
                    .modifier(SelectBoxStyle())
                    .frame(maxWidth: 240)
                    .disabled(activeProfile == nil)
                    .onChange(of: selectedPreference) { _, newValue in
                        commitPreference(newValue)
                    }
                }
                Text("🟢Choose a custom accent color for this profile. 'System' follows macOS settings.")
                    .font(.footnote)
                    .foregroundColor(.gray)
                    .frame(maxWidth: 500, alignment: .leading)

                Divider()
                    .padding(.vertical, 8)

                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("🟢Editor Overlay Brightness")
                                .font(.headline)
                            Text("🟢Adjust the transparency of the editor overlay background. Higher values are brighter / more opaque.")
                                .font(.footnote)
                                .foregroundColor(.gray)
                                .frame(maxWidth: 500, alignment: .leading)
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
                                unit: "percent"
                            )
                            .frame(width: 250)
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }

                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("🟢Tile Highlight Opacity")
                                .font(.headline)
                            Text("🟢Range 0.05–1.00. At 0.05: strokes 5%, highlighted strokes 10%, fill 7.5%. At 1.00 everything 100%.")
                                .font(.footnote)
                                .foregroundColor(.gray)
                                .frame(maxWidth: 500, alignment: .leading)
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
                                unit: "percent"
                            )
                            .frame(width: 250)
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
        .padding(16)
        .hairlineBorder()
        .padding(.horizontal, 16)
        .onAppear {
            if let profile = activeProfile {
                selectedPreference = profile.accentColorPreference
                overlayOpacity = profile.overlayOpacity
                tileOverlayOpacity = profile.tileOverlayOpacity
            }
        }
        .onChange(of: profileController.profiles) { _, _ in
            if let profile = activeProfile {
                if selectedPreference != profile.accentColorPreference {
                    selectedPreference = profile.accentColorPreference
                }
                if abs(overlayOpacity - profile.overlayOpacity) > 0.0001 {
                    overlayOpacity = profile.overlayOpacity
                }
                if abs(tileOverlayOpacity - profile.tileOverlayOpacity) > 0.0001 {
                    tileOverlayOpacity = profile.tileOverlayOpacity
                }
            }
        }
        // Respond instantly to global reset triggered in SettingsView
        .onReceive(NotificationCenter.default.publisher(for: .resetColorPreferences)) { _ in
            // Disable implicit animations to avoid flicker
            withAnimation(.none) {
                selectedPreference = .system
                overlayOpacity = 0.25
                tileOverlayOpacity = 0.25
            }
            // Forcefully persist even if values appear unchanged due to threshold logic
            forcePersistReset()
        }
    }
}

// MARK: - Forced Reset Persistence Helpers
private extension SettingsColorPreferenceSection {
    func forcePersistReset() {
        // We bypass the diff threshold by writing directly when needed.
        if var profile = activeProfile {
            var modified = profile
            var changed = false
            if modified.accentColorPreference != .system { modified.accentColorPreference = .system; changed = true }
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
            // Update accent color store explicitly (in case profile was already system to avoid stale UI)
            ColorStore.shared.updateAccentColor(for: .system)
        }
    }
}
