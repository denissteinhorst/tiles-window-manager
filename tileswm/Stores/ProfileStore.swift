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
        workerQueue.async { [weak self] in
            guard let self else { return }
            let adjusted = self.updateMonitorFrames(profile)
            do {
                try self.database.updateProfile(adjusted)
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
                    self.profiles = normalized
                    self.activeProfile = normalized.first(where: { $0.isActive })
                    self.currentProfile = self.activeProfile ?? normalized.first
                    if let active = self.activeProfile {
                        ColorStore.shared.applyActiveProfile(active)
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

    private func updateMonitorFrames(_ profile: Profile) -> Profile {
        var updatedProfile = profile
        let screens = NSScreen.screens
        for (index, monitor) in updatedProfile.monitors.enumerated() {
            if let matchingScreen = screens.first(where: { $0.localizedName == monitor.device }) {
                updatedProfile.monitors[index].frameX = matchingScreen.frame.minX
                updatedProfile.monitors[index].frameY = matchingScreen.frame.minY
            }
        }
        return updatedProfile
    }

    @objc private func handleDatabaseProfilesChange() {
        loadProfilesFromDatabase()
    }

    @objc private func handleDatabaseReset() {
        loadProfilesFromDatabase()
    }
}
