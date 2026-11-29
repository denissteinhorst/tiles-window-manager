// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation

enum SettingsTab: String {
    case general
    case backup      // Formerly `profiles` – now represents Backup & Restore content
    case profiles    // New empty Profiles tab (placeholder for future content)
    case debug

    var title: String {
        switch self {
        case .general: return LocalizationService.shared.string("settings.tabs.general")
        case .backup: return LocalizationService.shared.string("settings.tabs.backup")
        case .profiles: return LocalizationService.shared.string("settings.tabs.profiles")
        case .debug: return LocalizationService.shared.string("settings.tabs.debug")
        }
    }
}
