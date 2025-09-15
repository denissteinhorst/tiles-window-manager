import SwiftUI
import IOKit.graphics
import Foundation
import Combine

final class ProfileListViewController: ObservableObject {
    static let shared = ProfileListViewController()
    private let store = ProfileStore.shared
    private let maxProfiles = 8  // Add this constant
    private var monitorCheckTimer: Timer?
    private var lastKnownMonitorState: Set<String> = []
    private var cancellables = Set<AnyCancellable>()

    @Published private(set) var profiles: [Profile] = []
    @Published private(set) var activeProfileId: UUID?
    @Published var shouldFinalizeEdits: Bool = false
    @Published private(set) var newProfileId: UUID?

    private init() {
        profiles = store.profiles

        // Observe store changes
        store.$profiles
            .receive(on: DispatchQueue.main)
            .sink { [weak self] updatedProfiles in
                self?.profiles = updatedProfiles
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        // Load saved active profile by name
        if let savedProfileName = UserDefaults.standard.string(forKey: "activeProfileName"),
           let savedProfile = profiles.first(where: { $0.name == savedProfileName }) {
            setActiveProfile(savedProfile)
        } else {
            ensureActiveProfile()
        }
    }

    private func ensureActiveProfile() {
        // If no profile is active and we have profiles, activate the first one
        if (!profiles.contains(where: { $0.isActive }) && !profiles.isEmpty) {
            setActiveProfile(profiles[0])
        }
    }

    // MARK: - Profile Management
    func createProfile() {
        guard store.profiles.count < maxProfiles else { return }

        finalizeEdits() // Finalize any ongoing edits first

        let isFirstProfile = store.profiles.isEmpty
        let newProfile = Profile(
            name: "Start typing...",
            monitors: getConnectedScreens(),
            isActive: isFirstProfile
        )

        if store.createProfile(newProfile) {
            newProfileId = newProfile.id // Set the ID of the newly created profile
            objectWillChange.send()
            profiles = store.profiles  // Refresh profiles list from store

            if isFirstProfile {
                setActiveProfile(newProfile)
            }

            // Reset newProfileId after a short delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.newProfileId = nil
            }
        }
    }

    func deleteProfile(_ profile: Profile) {
        if profile.isActive {
            let remainingProfiles = profiles.filter { $0.id != profile.id }
            if !remainingProfiles.isEmpty {
                setActiveProfile(remainingProfiles[0])
            } else {
                activeProfileId = nil
            }
        }
        store.deleteProfile(profile)
    }

    func setActiveProfile(_ profile: Profile) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            // Update the active profile
            var updatedActiveProfile = profile
            updatedActiveProfile.isActive = true
            self.store.updateProfile(updatedActiveProfile)

            // Deactivate other profiles
            self.profiles.filter { $0.id != profile.id }.forEach { profile in
                var updatedProfile = profile
                updatedProfile.isActive = false
                self.store.updateProfile(updatedProfile)
            }

            self.activeProfileId = profile.id
            UserDefaults.standard.set(profile.id.uuidString, forKey: "activeProfileName")
            GlobalStore.shared.updateActiveProfile(profile.id.uuidString)
        }
    }

    func updateProfile(_ updatedProfile: Profile) {
        // Ensure we're on the main thread for all UI updates
        if Thread.isMainThread {
            store.updateProfile(updatedProfile)
            objectWillChange.send()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.store.updateProfile(updatedProfile)
                self?.objectWillChange.send()
            }
        }
    }

    // MARK: - Monitor Management
    func updateMonitorStatus() {
        // Always update monitor connection states even when tray menu is opened.
        profiles.forEach { profile in
            var updatedProfile = profile
            updatedProfile.monitors = setMonitorConnectionState(profile.monitors)
            store.updateProfile(updatedProfile)
        }
    }

    func startMonitorChecking() {
        monitorCheckTimer?.invalidate()
        monitorCheckTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateMonitorStatus()
        }
    }

    func stopMonitorChecking() {
        monitorCheckTimer?.invalidate()
        monitorCheckTimer = nil
    }

    private func hasMonitorStateChanged() -> Bool {
        let currentScreens = Set(NSScreen.screens.map { $0.localizedName })
        let hasChanged = currentScreens != lastKnownMonitorState
        if hasChanged {
            lastKnownMonitorState = currentScreens
        }
        return hasChanged
    }

    func finalizeEdits() {
        shouldFinalizeEdits = true
        DispatchQueue.main.async { [weak self] in
            self?.shouldFinalizeEdits = false
        }
    }

    deinit {
        stopMonitorChecking()
    }
}
