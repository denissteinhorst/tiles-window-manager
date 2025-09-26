import SwiftUI
import IOKit.graphics
import Foundation
import Combine

final class ProfileListViewController: ObservableObject {
    static let shared = ProfileListViewController()
    private let store = ProfileStore.shared
    private let maxProfiles = 8  // maximum number of profiles user can create
    private var monitorCheckTimer: Timer?
    private var lastKnownMonitorState: Set<String> = []
    private var cancellables = Set<AnyCancellable>()

    @Published private(set) var profiles: [Profile] = []
    @Published private(set) var activeProfileId: UUID?
    @Published var shouldFinalizeEdits: Bool = false
    @Published private(set) var newProfileId: UUID?

    private init() {
    profiles = store.profiles.sorted { $0.order < $1.order }

        // Observe store changes
        store.$profiles
            .receive(on: DispatchQueue.main)
            .sink { [weak self] updatedProfiles in
                self?.profiles = updatedProfiles.sorted { $0.order < $1.order }
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        // Load saved active profile (prefer ID, fallback to legacy name-based key)
        if let savedProfileId = UserDefaults.standard.string(forKey: "activeProfileId"),
           let uuid = UUID(uuidString: savedProfileId),
           let savedProfile = profiles.first(where: { $0.id == uuid }) {
            setActiveProfile(savedProfile)
        } else if let legacyValue = UserDefaults.standard.string(forKey: "activeProfileName") { // legacy (stored ID under wrong key previously)
            // Try interpreting legacy value first as UUID, else as a real name
            if let uuid = UUID(uuidString: legacyValue), let legacyProfile = profiles.first(where: { $0.id == uuid }) {
                // Migrate to new key
                UserDefaults.standard.set(uuid.uuidString, forKey: "activeProfileId")
                setActiveProfile(legacyProfile)
            } else if let byName = profiles.first(where: { $0.name == legacyValue }) {
                UserDefaults.standard.set(byName.id.uuidString, forKey: "activeProfileId")
                setActiveProfile(byName)
            } else {
                ensureActiveProfile()
            }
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
            name: "🟢Start typing...",
            monitors: getConnectedScreens(),
            isActive: isFirstProfile
        )

        if store.createProfile(newProfile) {
            newProfileId = newProfile.id // Set the ID of the newly created profile
            objectWillChange.send()
            profiles = store.profiles.sorted { $0.order < $1.order }  // Refresh profiles list from store

            if isFirstProfile {
                setActiveProfile(newProfile)
            }

            // Reset newProfileId after a short delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.newProfileId = nil
            }
        }
    }

    // MARK: - Reordering
    func moveProfile(fromOffsets: IndexSet, toOffset: Int) {
        store.moveProfile(fromOffsets: fromOffsets, toOffset: toOffset)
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
            self.store.setActiveProfile(updatedActiveProfile) // Publish immediately

            // Deactivate other profiles
            self.profiles.filter { $0.id != profile.id }.forEach { profile in
                var updatedProfile = profile
                updatedProfile.isActive = false
                self.store.updateProfile(updatedProfile)
            }

            self.activeProfileId = profile.id
            UserDefaults.standard.set(profile.id.uuidString, forKey: "activeProfileId")
            GlobalStore.shared.updateActiveProfile(profile.id.uuidString)

            // Update accent color environment when active profile changes
            ColorStore.shared.applyActiveProfile(updatedActiveProfile)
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

    // MARK: - Profile Cycling
    func advanceActiveProfile() {
        let currentProfiles = profiles
        guard !currentProfiles.isEmpty else { return }
        // Find active index
        let activeIndex = currentProfiles.firstIndex { $0.id == activeProfileId } ?? 0
        let nextIndex = (activeIndex + 1) % currentProfiles.count
        let nextProfile = currentProfiles[nextIndex]
        setActiveProfile(nextProfile)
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
