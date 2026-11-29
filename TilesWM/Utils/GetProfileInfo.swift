// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation

func getProfileInfo(_ profile: Profile?) -> String {
    if let profileData = try? JSONEncoder().encode(profile),
       let profileString = String(data: profileData, encoding: .utf8) {
        return profileString
    }
    return "No profile loaded"
}
