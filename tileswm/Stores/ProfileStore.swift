import Foundation
import SwiftUI

final class ProfileStore: ObservableObject {
    @Published private(set) var profiles: [Profile] = []
    @Published private(set) var currentProfile: Profile?
    @Published private(set) var activeProfile: Profile?
    @Published var showError = false

    static let shared = ProfileStore()

    private let database = DatabaseService.shared
    private let debugStore = DebugStore.shared
    private let globalStore = GlobalStore.shared
    private let workerQueue = DispatchQueue(label: "dev.steinhorst.tileswm.profileStore", qos: .userInitiated)

    private init() {
        loadProfilesFromDatabase()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDatabaseProfilesChange),
            name: .databaseProfilesDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDatabaseReset),
            name: .databaseDidReset,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Public API

    func reloadProfiles() {
        loadProfilesFromDatabase()
    }

    /// Publish a no-op change to force SwiftUI views that depend on `profiles`
    /// to recompute derived state (like compatibility) without touching the database.
    func notifyProfilesInvalidated() {
        DispatchQueue.main.async {
            self.profiles = self.profiles
        }
    }

    @discardableResult
    func createProfile(_ profile: Profile) -> Bool {
        var newProfile = profile
        newProfile.order = (profiles.map { $0.order }.max() ?? -1) + 1
        newProfile.accentColorPreference = globalStore.settings.accentColorPreference
        newProfile.overlayOpacity = globalStore.settings.overlayOpacity
        newProfile.tileOverlayOpacity = globalStore.settings.tileOverlayOpacity

        do {
            try database.insertProfile(newProfile)
            return true
        } catch {
            showError = true
            debugStore.addMessage(
                source: "ProfileStore",
                message: "Failed to create profile: \(error.localizedDescription)",
                group: "Error"
            )
            return false
        }
    }

    func updateProfile(_ profile: Profile) {
        // Preserve saved monitor geometry (width/height/frame) and only persist exactly what caller provides.
        // This prevents mini previews from shifting to match the current physical screen orientation automatically.
        workerQueue.async { [weak self] in
            guard let self else { return }
            do {
                try self.database.updateProfile(profile)
            } catch {
                DispatchQueue.main.async { self.showError = true }
                self.debugStore.addMessage(
                    source: "ProfileStore",
                    message: "Failed to update profile: \(error.localizedDescription)",
                    group: "Error"
                )
            }
        }
    }

    func deleteProfile(_ profile: Profile) {
        do {
            try database.deleteProfile(profile.id)
        } catch {
            showError = true
            debugStore.addMessage(
                source: "ProfileStore",
                message: "Failed to delete profile: \(error.localizedDescription)",
                group: "Error"
            )
        }
    }

    func readProfile(byId id: UUID) -> Profile? {
        profiles.first(where: { $0.id == id })
    }

    func getActiveProfile() -> Profile? {
        activeProfile
    }

    func setActiveProfile(_ profile: Profile?) {
        do {
            try database.setActiveProfile(profile?.id)
            globalStore.updateActiveProfile(profile?.id.uuidString)
        } catch {
            showError = true
            debugStore.addMessage(
                source: "ProfileStore",
                message: "Failed to set active profile: \(error.localizedDescription)",
                group: "Error"
            )
        }
    }

    func applyAccentPreferenceToAllProfiles(_ preference: AccentColorPreference) {
        workerQueue.async { [weak self] in
            guard let self else { return }
            do {
                try self.database.updateAllProfileAccents(to: preference)
                DispatchQueue.main.async {
                    self.profiles = self.profiles.map { profile in
                        var mutable = profile
                        mutable.accentColorPreference = preference
                        return mutable
                    }
                    if var active = self.activeProfile {
                        active.accentColorPreference = preference
                        self.activeProfile = active
                    }
                    if var current = self.currentProfile {
                        current.accentColorPreference = preference
                        self.currentProfile = current
                    }
                }
            } catch {
                DispatchQueue.main.async { self.showError = true }
                self.debugStore.addMessage(
                    source: "ProfileStore",
                    message: "Failed to propagate accent preference: \(error.localizedDescription)",
                    group: "Error"
                )
            }
        }
    }

    func moveProfile(fromOffsets: IndexSet, toOffset: Int) {
        var ordered = profiles.sorted { $0.order < $1.order }
        ordered.move(fromOffsets: fromOffsets, toOffset: toOffset)
        ordered = ordered.enumerated().map { index, profile in
            var mutable = profile
            mutable.order = index
            return mutable
        }
        do {
            try database.reorderProfiles(ordered)
        } catch {
            showError = true
            debugStore.addMessage(
                source: "ProfileStore",
                message: "Failed to reorder profiles: \(error.localizedDescription)",
                group: "Error"
            )
        }
    }

    // MARK: - Private Helpers

    private func loadProfilesFromDatabase() {
        workerQueue.async { [weak self] in
            guard let self else { return }
            do {
                let fetched = try self.database.fetchProfiles()
                let normalized = fetched.sorted { $0.order < $1.order }
                DispatchQueue.main.async {
                    var adjustedProfiles = normalized
                    if let existingIndex = adjustedProfiles.firstIndex(where: { $0.isActive }) {
                        let active = adjustedProfiles[existingIndex]
                        self.profiles = adjustedProfiles
                        self.activeProfile = active
                        self.currentProfile = active
                        ColorStore.shared.applyActiveProfile(active)
                    } else if !adjustedProfiles.isEmpty {
                        adjustedProfiles[0].isActive = true
                        let active = adjustedProfiles[0]
                        self.profiles = adjustedProfiles
                        self.activeProfile = active
                        self.currentProfile = active
                        ColorStore.shared.applyActiveProfile(active)
                        self.setActiveProfile(active)
                    } else {
                        self.profiles = []
                        self.activeProfile = nil
                        self.currentProfile = nil
                    }
                }
            } catch {
                DispatchQueue.main.async { self.showError = true }
                self.debugStore.addMessage(
                    source: "ProfileStore",
                    message: "Failed to load profiles: \(error.localizedDescription)",
                    group: "Error"
                )
            }
        }
    }

    // Preserve stored frames as-is to reflect the profile's saved geometry.
    // Connection status is handled elsewhere (setMonitorConnectionState).
    private func updateMonitorFrames(_ profile: Profile) -> Profile { profile }

    @objc private func handleDatabaseProfilesChange() {
        loadProfilesFromDatabase()
    }

    @objc private func handleDatabaseReset() {
        loadProfilesFromDatabase()
    }
}
