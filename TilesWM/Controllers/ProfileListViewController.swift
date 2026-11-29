// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit
import IOKit.graphics
import Foundation
import Combine

final class ProfileListViewController: ObservableObject {
    static let shared = ProfileListViewController()
    private let store = ProfileStore.shared
    private let debugStore = DebugStore.shared
    private let notificationService = NotificationService.shared
    private let globalStore = GlobalStore.shared
    private let maxProfiles = 99  // maximum number of profiles user can create
    private var monitorCheckTimer: Timer?
    private var lastKnownMonitorState: Set<String> = []
    private var cancellables = Set<AnyCancellable>()
    private var pendingFocusRefresh: DispatchWorkItem?
    private var lastScreenSignature: String?
    // Cooldown to prevent rapid re-triggering of Auto-Mapping profile creation
    private var lastAutoMapCreation: Date = .distantPast
    private let autoMapCooldown: TimeInterval = 0.5
    // Cooldown to prevent rapid duplicate profile creation (e.g., double-clicks)
    private var lastDuplicateCreation: Date = .distantPast
    private let duplicateCooldown: TimeInterval = 0.5

    @Published private(set) var profiles: [Profile] = []
    @Published private(set) var activeProfileId: UUID?
    @Published var shouldFinalizeEdits: Bool = false
    @Published private(set) var newProfileId: UUID?
    @Published private(set) var isProfileNameEditingActive: Bool = false
    // Hint UI: temporarily highlight the Profile Editor icon for a given profile
    @Published var highlightEditorIconProfileId: UUID?
    private var highlightResetTask: DispatchWorkItem?
    private var suppressActivationNotification = true
    private var activeNameEditSessions: Int = 0
    private var pendingActivationProfileId: UUID?

    private init() {
        profiles = store.profiles.sorted { $0.order < $1.order }
        if let initialActive = store.getActiveProfile() ?? profiles.first(where: { $0.isActive }) {
            activeProfileId = initialActive.id
        } else {
            activeProfileId = nil
        }

        // React to system display changes globally (plug/unplug, resolution/orientation changes)
        // so we can re-evaluate profile compatibility and auto-pick the best matching profile
        // even when the Settings window isn't open.
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                // Use the same debounced logic used by Settings focus refresh.
                self?.refreshCompatibilityOnFocus()
            }
            .store(in: &cancellables)

        // Observe store changes
        store.$profiles
            .receive(on: DispatchQueue.main)
            .sink { [weak self] updatedProfiles in
                guard let self else { return }
                self.profiles = updatedProfiles.sorted { $0.order < $1.order }
                if let active = self.store.getActiveProfile() {
                    self.activeProfileId = active.id
                } else if let first = self.profiles.first(where: { $0.isActive }) {
                    self.activeProfileId = first.id
                }
                // Ensure active profile remains orientation-compatible
                self.enforceActiveProfileCompatibility()
                self.objectWillChange.send()
            }
            .store(in: &cancellables)

        store.$activeProfile
            .receive(on: DispatchQueue.main)
            .sink { [weak self] profile in
                guard let self else { return }
                self.activeProfileId = profile?.id
                self.globalStore.applyActiveProfileOverrides(profile)
            }
            .store(in: &cancellables)

        // Load saved active profile (prefer ID, fallback to legacy name-based key)
        if let savedProfileId = UserDefaults.standard.string(forKey: "activeProfileId"),
           let uuid = UUID(uuidString: savedProfileId),
           let savedProfile = profiles.first(where: { $0.id == uuid }) {
            // Restoring persisted selection is not a user-initiated change; keep notifications silent here.
            setActiveProfile(savedProfile, suppressNotification: true)
            enforceActiveProfileCompatibility()
        } else if let legacyValue = UserDefaults.standard.string(forKey: "activeProfileName") { // legacy (stored ID under wrong key previously)
            // Try interpreting legacy value first as UUID, else as a real name
            if let uuid = UUID(uuidString: legacyValue), let legacyProfile = profiles.first(where: { $0.id == uuid }) {
                // Migrate to new key
                UserDefaults.standard.set(uuid.uuidString, forKey: "activeProfileId")
                setActiveProfile(legacyProfile, suppressNotification: true)
                enforceActiveProfileCompatibility()
            } else if let byName = profiles.first(where: { $0.name == legacyValue }) {
                UserDefaults.standard.set(byName.id.uuidString, forKey: "activeProfileId")
                setActiveProfile(byName, suppressNotification: true)
                enforceActiveProfileCompatibility()
            } else {
                ensureActiveProfile()
            }
        } else {
            ensureActiveProfile()
        }

        DispatchQueue.main.async { [weak self] in
            self?.suppressActivationNotification = false
        }
    }

    private func ensureActiveProfile() {
        // If no profile is active and we have profiles, activate the first compatible one by order
        guard !profiles.isEmpty else { return }
        if !profiles.contains(where: { $0.isActive }) {
            if let firstCompatible = profiles.sorted(by: { $0.order < $1.order }).first(where: { isProfileOrientationCompatible($0).compatible }) {
                setActiveProfile(firstCompatible, suppressNotification: true)
            }
        }
    }

    // MARK: - UI Hints
    /// Temporarily request a glow highlight around the Profile Editor icon for the given profile.
    /// Automatically clears after the provided duration or when `clearEditorIconHint()` is called.
    func showEditorIconHint(for profileId: UUID, duration: TimeInterval = 4.0) {
        highlightResetTask?.cancel()
        highlightEditorIconProfileId = profileId
        let task = DispatchWorkItem { [weak self] in self?.highlightEditorIconProfileId = nil }
        highlightResetTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: task)
    }

    /// Clear any active glow highlight request for the Profile Editor icon.
    func clearEditorIconHint() {
        highlightResetTask?.cancel(); highlightResetTask = nil
        highlightEditorIconProfileId = nil
    }

    private func enforceActiveProfileCompatibility() {
        guard !profiles.isEmpty else { return }

        // Determine the best compatible profile according to priority:
        // 1) Highest monitor count
        // 2) Then lowest order (first in list)
        func bestCompatibleProfile() -> Profile? {
            profiles
                .filter { isProfileOrientationCompatible($0).compatible }
                .sorted { lhs, rhs in
                    if lhs.monitors.count != rhs.monitors.count {
                        return lhs.monitors.count > rhs.monitors.count
                    }
                    return lhs.order < rhs.order
                }
                .first
        }

        let active = store.getActiveProfile()
        let best = bestCompatibleProfile()

        if let active = active {
            let compat = isProfileOrientationCompatible(active)
            if !compat.compatible {
                // Active no longer compatible -> switch to best compatible if any, else clear
                if let best { setActiveProfile(best, suppressNotification: true) } else { setActiveProfile(nil, suppressNotification: true) }
            } else if let best = best, best.id != active.id, best.monitors.count > active.monitors.count {
                // Active is compatible but a higher-priority profile exists now (e.g., monitors reconnected)
                setActiveProfile(best, suppressNotification: true)
            }
        } else if let best = best {
            // No active profile -> set best compatible
            setActiveProfile(best, suppressNotification: true)
        }
    }

    // MARK: - External refresh hook
    /// Call when the Settings window regains focus to force a UI refresh of
    /// compatibility-dependent lists and ensure the active profile remains valid.
    func refreshCompatibilityOnFocus() {
        // Debounce to avoid thrashing on rapid focus/parameter changes
        pendingFocusRefresh?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }

            // Compute a lightweight screen signature (names + frames)
            let screens = NSScreen.screens
            let signature = screens
                .sorted { $0.localizedName < $1.localizedName }
                .map { s in
                    let f = s.frame
                    return "\(s.localizedName):\(Int(f.origin.x)),\(Int(f.origin.y)),\(Int(f.size.width))x\(Int(f.size.height))"
                }
                .joined(separator: "|")

            // Skip if nothing changed since last refresh
            if self.lastScreenSignature == signature { return }
            self.lastScreenSignature = signature

            // Cheap publish to force recompute in SwiftUI without DB hit
            self.store.notifyProfilesInvalidated()

            // Update connection flags used by UI
            self.updateMonitorStatus()

            // Ensure active profile remains valid
            self.enforceActiveProfileCompatibility()
        }
        pendingFocusRefresh = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: workItem)
    }

    // MARK: - Profile Management
    func createProfile() {
        guard store.profiles.count < maxProfiles else { return }

        finalizeEdits() // Finalize any ongoing edits first

        let isFirstProfile = store.profiles.isEmpty
        let newProfile = Profile(
            name: LocalizationService.shared.string("profiles.start_typing"),
            monitors: getConnectedScreens(),
            isActive: isFirstProfile
        )

        if store.createProfile(newProfile) {
            newProfileId = newProfile.id
            // If there is currently no active profile (e.g., after an orientation change)
            // and the newly created profile matches the current monitor arrangement,
            // activate it immediately for a smooth experience.
            if isFirstProfile {
                // Defer notification until user confirms the profile name
                pendingActivationProfileId = newProfile.id
                setActiveProfile(newProfile, suppressNotification: true)
            } else if store.getActiveProfile() == nil {
                let compat = isProfileOrientationCompatible(newProfile)
                if compat.compatible {
                    pendingActivationProfileId = newProfile.id
                    setActiveProfile(newProfile, suppressNotification: true)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.newProfileId = nil
            }
        }
    }

    /// Create a profile auto-filled with tiles derived from the current on-screen windows.
    func createAutoMappedProfile() {
        guard store.profiles.count < maxProfiles else { return }

        // Prevent rapid duplicate creations (double-clicks) within a short window
        let now = Date()
        if now.timeIntervalSince(lastAutoMapCreation) < autoMapCooldown { return }
        lastAutoMapCreation = now
        finalizeEdits()

        // Build a profile using the snapshot service
        guard let profile = WindowSnapshotService.shared.buildAutoMappedProfile() else {
            // No windows found or an error occurred — do nothing, keep UX quiet
            return
        }

        if store.createProfile(profile) {
            newProfileId = profile.id

            // Always activate the newly created auto-mapped profile (if compatible),
            // so it's selected and ready for immediate use/renaming.
            let compat = isProfileOrientationCompatible(profile)
            if compat.compatible {
                // Defer notification until user confirms the profile name
                pendingActivationProfileId = profile.id
                setActiveProfile(profile, suppressNotification: true)
            }

            // Clear new-profile marker after a short delay to let UI auto-focus the name field
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.newProfileId = nil
            }
        }
    }

    func duplicateProfile(_ profile: Profile) {
        guard profiles.count < maxProfiles else { return }

        // Prevent rapid duplicate creations (double-clicks) within a short window
        let now = Date()
        if now.timeIntervalSince(lastDuplicateCreation) < duplicateCooldown { return }
        lastDuplicateCreation = now

        finalizeEdits()

        let duplicatedName = generateUniqueDuplicateName(for: profile.name)
        let duplicatedMonitors = profile.monitors.map { monitor -> Monitor in
            let clonedTiles = monitor.tiles.map { tile in
                Tile(
                    id: UUID(),
                    startX: tile.startX,
                    startY: tile.startY,
                    endX: tile.endX,
                    endY: tile.endY,
                    zIndex: tile.zIndex,
                    size: tile.size
                )
            }
            return Monitor(
                id: UUID(),
                device: monitor.device,
                totalWidth: monitor.totalWidth,
                totalHeight: monitor.totalHeight,
                frameX: monitor.frameX,
                frameY: monitor.frameY,
                tiles: clonedTiles,
                isConnected: monitor.isConnected
            )
        }

        let duplicate = Profile(
            name: duplicatedName,
            monitors: duplicatedMonitors,
            isActive: false,
            order: profile.order + 1,
            overlayOpacity: profile.overlayOpacity,
            tileOverlayOpacity: profile.tileOverlayOpacity,
            utilityKeyOverride: profile.utilityKeyOverride,
            accentColorOverride: profile.accentColorOverride
        )

        guard store.createProfile(duplicate) else { return }

        let duplicateId = duplicate.id
        newProfileId = duplicateId

        // Restore per-profile visual preferences (createProfile applies global defaults).
        store.updateProfile(duplicate)

        debugStore.addMessage(
            source: "ProfileListViewController",
            message: "Duplicated profile ‘\(profile.name)’ as ‘\(duplicatedName)’",
            group: "Profiles"
        )

        // Clear new-profile marker after UI had a chance to auto-focus the name field
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.newProfileId = nil
        }

        // Reorder asynchronously so the duplicate appears directly after the original profile
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self else { return }
            guard
                let originalIndex = self.profiles.firstIndex(where: { $0.id == profile.id }),
                let newIndex = self.profiles.firstIndex(where: { $0.id == duplicateId })
            else { return }

            let desiredOffset = min(originalIndex + 2, self.profiles.count)
            if newIndex != originalIndex + 1 {
                self.moveProfile(fromOffsets: IndexSet(integer: newIndex), toOffset: desiredOffset)
            }
        }
    }

    // MARK: - Reordering
    func moveProfile(fromOffsets: IndexSet, toOffset: Int) {
        store.moveProfile(fromOffsets: fromOffsets, toOffset: toOffset)
    }

    func moveProfile(_ profile: Profile, direction: Int) {
        let ordered = profiles.sorted { $0.order < $1.order }
        guard let currentIndex = ordered.firstIndex(where: { $0.id == profile.id }) else { return }

        let targetIndex = currentIndex + direction
        guard targetIndex >= 0, targetIndex < ordered.count else { return }

        let toOffset = direction > 0 ? min(targetIndex + 1, ordered.count) : targetIndex
        moveProfile(fromOffsets: IndexSet(integer: currentIndex), toOffset: toOffset)
    }

    func deleteProfile(_ profile: Profile) {
        if profile.isActive {
            let remainingProfiles = profiles.filter { $0.id != profile.id }
            if let next = remainingProfiles.first {
                setActiveProfile(next)
            } else {
                activeProfileId = nil
            }
        }
        store.deleteProfile(profile)
    }

    func setActiveProfile(_ profile: Profile?, suppressNotification: Bool = false) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let previousId = self.activeProfileId
            let targetId = profile?.id
            if previousId == targetId { return }
            if let profile {
                // Prevent activating incompatible profiles
                let compat = isProfileOrientationCompatible(profile)
                guard compat.compatible else {
                    NSSound.beep()
                    return
                }
                self.activeProfileId = profile.id
                self.store.setActiveProfile(profile)
                UserDefaults.standard.set(profile.id.uuidString, forKey: "activeProfileId")
                    self.globalStore.applyActiveProfileOverrides(profile)
                if !self.suppressActivationNotification && !suppressNotification {
                    self.notificationService.notifyProfileActivated(profile: profile)
                }
            } else {
                self.activeProfileId = nil
                self.store.setActiveProfile(nil)
                UserDefaults.standard.removeObject(forKey: "activeProfileId")
                    self.globalStore.applyActiveProfileOverrides(nil)
            }
        }
    }

    func updateProfile(_ updatedProfile: Profile) {
        // Ensure we're on the main thread for all UI updates
        store.updateProfile(updatedProfile)
    }

    func confirmProfileActivation(for profileId: UUID) {
        // Called when user confirms a profile name after creation
        guard pendingActivationProfileId == profileId else { return }
        pendingActivationProfileId = nil

        // Fetch the latest profile from the store to get the updated name
        if let profile = store.profiles.first(where: { $0.id == profileId }), profile.isActive {
            notificationService.notifyProfileActivated(profile: profile)
        }
    }

    // MARK: - Profile Cycling
    private func cyclingCandidates() -> [Profile] {
        let ordered = profiles.sorted { $0.order < $1.order }
        let compatible = ordered.filter { isProfileOrientationCompatible($0).compatible }
        return compatible.isEmpty ? ordered : compatible
    }

    func activateNextProfile() {
        let candidates = cyclingCandidates()
        guard !candidates.isEmpty else { return }

        let targetIndex: Int
        if let activeId = activeProfileId, let currentIndex = candidates.firstIndex(where: { $0.id == activeId }) {
            targetIndex = (currentIndex + 1) % candidates.count
        } else {
            targetIndex = 0
        }

        let target = candidates[targetIndex]
        if target.id != activeProfileId {
            setActiveProfile(target)
        }
    }

    func activatePreviousProfile() {
        let candidates = cyclingCandidates()
        guard !candidates.isEmpty else { return }

        let targetIndex: Int
        if let activeId = activeProfileId, let currentIndex = candidates.firstIndex(where: { $0.id == activeId }) {
            targetIndex = (currentIndex - 1 + candidates.count) % candidates.count
        } else {
            targetIndex = candidates.count - 1
        }

        let target = candidates[targetIndex]
        if target.id != activeProfileId {
            setActiveProfile(target)
        }
    }

    // MARK: - Monitor Management
    func updateMonitorStatus() {
        // Update connection state in-memory only; do not persist geometry updates here.
        let refreshed = profiles.map { profile -> Profile in
            var p = profile
            p.monitors = setMonitorConnectionState(p.monitors)
            return p
        }
        self.profiles = refreshed
    }

    func startMonitorChecking() {
        monitorCheckTimer?.invalidate()
        monitorCheckTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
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

    func beginProfileNameEditing() {
        if Thread.isMainThread {
            activeNameEditSessions += 1
            isProfileNameEditingActive = activeNameEditSessions > 0
        } else {
            DispatchQueue.main.async { [weak self] in self?.beginProfileNameEditing() }
        }
    }

    func endProfileNameEditing() {
        if Thread.isMainThread {
            if activeNameEditSessions > 0 { activeNameEditSessions -= 1 }
            isProfileNameEditingActive = activeNameEditSessions > 0
        } else {
            DispatchQueue.main.async { [weak self] in self?.endProfileNameEditing() }
        }
    }

    private func generateUniqueDuplicateName(for baseName: String) -> String {
        let trimmed = baseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedBase = trimmed.isEmpty ? "Profile" : trimmed
        let existingNames = Set(profiles.map { $0.name })

        let primarySuffix = " Copy"
        let firstCandidate = buildDuplicateName(base: normalizedBase, suffix: primarySuffix)
        if !existingNames.contains(firstCandidate) { return firstCandidate }

        var index = 2
        while true {
            let suffix = " Copy \(index)"
            let candidate = buildDuplicateName(base: normalizedBase, suffix: suffix)
            if !existingNames.contains(candidate) { return candidate }
            index += 1
        }
    }

    private func buildDuplicateName(base: String, suffix: String) -> String {
        let limit = Profile.maxNameLength
        let maxBaseLength = max(0, limit - suffix.count)
        let truncatedBase = String(base.prefix(maxBaseLength))
        guard !truncatedBase.isEmpty else { return String(suffix.prefix(limit)) }
        return truncatedBase + suffix
    }

    deinit {
        stopMonitorChecking()
    }
}
