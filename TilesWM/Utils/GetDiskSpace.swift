// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation

func getDiskSpace() -> String {
    if let mainVolume = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil)?
        .first(where: { $0.path == "/" }) {
        do {
            let values = try mainVolume.resourceValues(forKeys: [.volumeAvailableCapacityKey])
            if let availableCapacity = values.volumeAvailableCapacity {
                return "\(availableCapacity / 1024 / 1024 / 1024) GB"
            }
        } catch { }
    }
    return "Unknown"
}
