import Foundation
import SwiftUI

// MARK: - Store Setup
class ProfileStore: ObservableObject {
    @Published private(set) var profiles: [Profile] = []
    @Published private(set) var currentProfile: Profile?  // Add this line
    @Published private(set) var activeProfile: Profile?
    @Published var showError = false
    private let fileManager = FileManager.default
    private let profilesURL: URL

    static let shared = ProfileStore()

    private init() {
        let applicationSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.tileswm"
        let appFolder = applicationSupport.appendingPathComponent(bundleIdentifier)
        profilesURL = appFolder.appendingPathComponent("profiles.json")

        // Create directory if needed
        try? fileManager.createDirectory(at: appFolder, withIntermediateDirectories: true)

        // Load profiles
        loadProfiles()
    }

    // MARK: - Basic CRUD Operations

    /// Loads all profiles from UserDefaults
    private func loadProfiles() {
        do {
            let data = try Data(contentsOf: profilesURL)
            var loadedProfiles = try JSONDecoder().decode([Profile].self, from: data)

            // Update monitor frames for all profiles
            loadedProfiles = loadedProfiles.map { updateMonitorFrames($0) }
            // Normalize order (assign incremental if missing / duplicates)
            let sortedByExisting = loadedProfiles.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
            profiles = sortedByExisting.enumerated().map { idx, p in
                var cp = p
                cp.order = idx
                return cp
            }
            activeProfile = profiles.first { $0.isActive }
            // Persist normalized ordering if it changed from source
            try? saveProfiles()
        } catch {
            NSLog("Failed to read profiles: \(error)")
            // Start with empty profiles list instead of showing error
            profiles = []
            activeProfile = nil
        }
    }

    /// Public method to reload profiles
    func reloadProfiles() {
        loadProfiles()
    }

    /// Saves current profiles state to UserDefaults
    /// Throws: EncodingError if profiles cannot be encoded
    func saveProfiles() throws {
        let encodedData = try JSONEncoder().encode(profiles)
        try encodedData.write(to: profilesURL)
    }

    /// Creates and saves a new profile
    /// Returns: Boolean indicating success
    @discardableResult
    func createProfile(_ profile: Profile) -> Bool {
        var newProfile = profile
        newProfile.order = (profiles.map { $0.order }.max() ?? -1) + 1
        profiles.append(newProfile)

        do {
            let encodedData = try JSONEncoder().encode(profiles)
            try encodedData.write(to: profilesURL)
            return true
        } catch {
            NSLog("Failed to create profile: \(error)")
            return false
        }
    }

    // MARK: - Profile Management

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

    /// Updates an existing profile and saves changes
    func updateProfile(_ profile: Profile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            let updatedProfile = updateMonitorFrames(profile)
            profiles[index] = updatedProfile
            do {
                try saveProfiles()
                objectWillChange.send()  // Explicitly notify observers
            } catch {
                NSLog("Failed to update profile: \(error)")
            }
        }
    }

    /// Removes a profile and saves changes
    func deleteProfile(_ profile: Profile) {
        do {
            if profiles.contains(where: { $0.id == profile.id }) {
                profiles.removeAll { $0.id == profile.id }
                // Re-normalize order
                profiles = profiles.enumerated().map { idx, p in
                    var cp = p; cp.order = idx; return cp
                }
                try saveProfiles()
            } else {
                throw NSError(
                    domain: "ProfileStore",
                    code: 404,
                    userInfo: [NSLocalizedDescriptionKey: "Profile not found"]
                )
            }
        } catch {
            NSLog("Failed to delete profile: \(error)")
        }
    }

    /// Fetches a specific profile by ID
    /// Returns: Optional Profile if found
    func readProfile(byId id: UUID) -> Profile? {
        do {
            guard let profile = profiles.first(where: { $0.id == id }) else {
                throw NSError(
                    domain: "ProfileStore",
                    code: 404,
                    userInfo: [NSLocalizedDescriptionKey: "Profile not found"]
                )
            }
            return profile
        } catch {
            NSLog("Failed to read profile: \(error)")
            return nil
        }
    }

    /// Gets the active profile
    /// Returns: Optional Profile if found
    func getActiveProfile() -> Profile? {
        activeProfile = profiles.first { $0.isActive }
        return activeProfile
    }

    /// Sets the active profile
    func setActiveProfile(_ profile: Profile?) {
        // Update isActive flags consistently
        if let profile = profile {
            profiles = profiles.map { existing in
                var mutable = existing
                mutable.isActive = (existing.id == profile.id)
                return mutable
            }
            activeProfile = profiles.first(where: { $0.id == profile.id })
        } else {
            profiles = profiles.map { var mutable = $0; mutable.isActive = false; return mutable }
            activeProfile = nil
        }
        do { try saveProfiles() } catch { NSLog("Failed to persist active profile change: \(error)") }
        objectWillChange.send()
    }

    // MARK: - Reordering
    /// Reorder profiles by moving the profile with id fromIndex to toIndex (in visual order).
    func moveProfile(fromOffsets: IndexSet, toOffset: Int) {
        var ordered = profiles.sorted { $0.order < $1.order }
        ordered.move(fromOffsets: fromOffsets, toOffset: toOffset)
        ordered = ordered.enumerated().map { idx, p in var cp = p; cp.order = idx; return cp }
        profiles = ordered
        do { try saveProfiles() } catch { NSLog("Failed to save reordered profiles: \(error)") }
        objectWillChange.send()
    }
}
