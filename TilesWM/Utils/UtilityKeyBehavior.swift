// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import CoreGraphics

/// Describes the active mode for the utility key.
enum UtilityKeyMode: Equatable {
    case modifier
    case alwaysActive

    init(key: UtilityKey) {
        self = key.isAlwaysActive ? .alwaysActive : .modifier
    }

    var requiresPhysicalInput: Bool {
        switch self {
        case .modifier:
            return true
        case .alwaysActive:
            return false
        }
    }
}

/// Centralises behaviour differences between modifier-based and Always Active utility key modes.
enum UtilityKeyBehavior {
    private static let modifierTileRefreshInterval: TimeInterval = 0.10
    private static let alwaysActiveTileRefreshInterval: TimeInterval = 0.05
    private static let modifierWindowCheckInterval: TimeInterval = 0.10
    private static let alwaysActiveWindowCheckInterval: TimeInterval = 0.05
    private static let modifierDragThreshold: CGFloat = 3.0
    private static let alwaysActiveDragThreshold: CGFloat = 1.25

    static func mode(for key: UtilityKey) -> UtilityKeyMode {
        UtilityKeyMode(key: key)
    }

    static func tileRefreshInterval(for key: UtilityKey) -> TimeInterval {
        switch mode(for: key) {
        case .modifier:
            return modifierTileRefreshInterval
        case .alwaysActive:
            return alwaysActiveTileRefreshInterval
        }
    }

    static func windowCheckInterval(for key: UtilityKey) -> TimeInterval {
        switch mode(for: key) {
        case .modifier:
            return modifierWindowCheckInterval
        case .alwaysActive:
            return alwaysActiveWindowCheckInterval
        }
    }

    static func dragThreshold(for key: UtilityKey) -> CGFloat {
        switch mode(for: key) {
        case .modifier:
            return modifierDragThreshold
        case .alwaysActive:
            return alwaysActiveDragThreshold
        }
    }

    static func defaultPressedState(for key: UtilityKey, isDeactivationPressed: Bool) -> Bool {
        desiredPressedState(for: key, physicalPress: false, isDeactivationPressed: isDeactivationPressed)
    }

    static func desiredPressedState(for key: UtilityKey, physicalPress: Bool, isDeactivationPressed: Bool) -> Bool {
        switch mode(for: key) {
        case .modifier:
            return physicalPress
        case .alwaysActive:
            return !isDeactivationPressed
        }
    }
}
