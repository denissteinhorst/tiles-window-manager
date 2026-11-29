// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import AppKit

/// Coordinator to handle NSMenu actions for profile rows
final class ProfileRowCoordinator: NSObject {
    static let shared = ProfileRowCoordinator()

    struct UtilityKeySelection {
        let profileId: UUID
        let key: UtilityKey?
    }

    struct DeactivationKeySelection {
        let key: UtilityKey?
    }

    struct AccentColorSelection {
        let profileId: UUID
        let preference: AccentColorPreference?
    }

    @objc func selectUtilityKeyOverride(_ sender: NSMenuItem) {
        guard let selection = sender.representedObject as? UtilityKeySelection else { return }

        let controller = ProfileListViewController.shared
        guard let profile = controller.profiles.first(where: { $0.id == selection.profileId }) else { return }

        var updated = profile
        updated.utilityKeyOverride = selection.key
        controller.updateProfile(updated)

        if controller.activeProfileId == profile.id {
            GlobalStore.shared.applyActiveProfileOverrides(updated)
        }
    }

    @objc func selectDeactivationKey(_ sender: NSMenuItem) {
        guard let selection = sender.representedObject as? DeactivationKeySelection else { return }
        GlobalStore.shared.updateDeactivationKey(selection.key)
    }

    @objc func selectAccentColorOverride(_ sender: NSMenuItem) {
        guard let selection = sender.representedObject as? AccentColorSelection else { return }

        let controller = ProfileListViewController.shared
        guard let profile = controller.profiles.first(where: { $0.id == selection.profileId }) else { return }

        var updated = profile
        updated.accentColorOverride = selection.preference
        controller.updateProfile(updated)

        if controller.activeProfileId == profile.id {
            ColorStore.shared.updateAccentColor(for: selection.preference ?? GlobalStore.shared.settings.accentColorPreference)
        }
    }

    @objc func duplicateProfile(_ sender: NSMenuItem) {
        guard let profileId = sender.representedObject as? UUID else { return }

        let controller = ProfileListViewController.shared
        guard controller.profiles.contains(where: { $0.id == profileId }) else { return }

        // Trigger duplicate logic - this would need to be coordinated with the view
        NotificationCenter.default.post(name: .duplicateProfile, object: nil, userInfo: ["profileId": profileId])
    }
}

extension Notification.Name {
    static let duplicateProfile = Notification.Name("duplicateProfile")
}
