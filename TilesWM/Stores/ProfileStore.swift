// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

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
    private var onboardingCheckScheduled = false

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
        newProfile.name = Profile.clampedName(newProfile.name)
        newProfile.order = (profiles.map { $0.order }.max() ?? -1) + 1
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
            var sanitized = profile
            sanitized.name = Profile.clampedName(profile.name)
            do {
                try self.database.updateProfile(sanitized)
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
            globalStore.applyActiveProfileOverrides(profile)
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
                    // Never auto-activate a profile here. Load exactly what's in the DB and
                    // let higher-level controllers decide on compatibility and activation.
                    // This avoids a deactivate/reactivate loop when no compatible profile exists
                    // (e.g., after a monitor orientation change).
                    let adjustedProfiles = normalized

                    self.profiles = adjustedProfiles
                    self.evaluateOnboardingDisplay(for: adjustedProfiles)

                    if let active = adjustedProfiles.first(where: { $0.isActive }) {
                        self.activeProfile = active
                        self.currentProfile = active
                        self.globalStore.applyActiveProfileOverrides(active)
                        // Keep global in sync so DebugView shows the current active profile
                        self.globalStore.updateActiveProfile(active.id.uuidString)
                    } else {
                        self.activeProfile = nil
                        self.currentProfile = nil
                        // Clear global active profile reference
                        self.globalStore.applyActiveProfileOverrides(nil)
                        self.globalStore.updateActiveProfile(nil)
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
        onboardingCheckScheduled = false
        loadProfilesFromDatabase()
    }

    private func evaluateOnboardingDisplay(for profiles: [Profile]) {
        guard profiles.isEmpty else { return }
        guard !globalStore.suppressOnboarding else { return }
        guard !onboardingCheckScheduled else { return }
        onboardingCheckScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            OnboardingWindowController.shared.showIfNeededForEmptyProfiles()
        }
    }
}
