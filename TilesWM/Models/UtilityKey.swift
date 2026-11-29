// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation

enum UtilityKey: String, Codable, Equatable, CaseIterable, Identifiable, CustomStringConvertible {
    case alwaysActiveMode = "always_active_mode"
    case leftShift = "left_shift"
    case rightShift = "right_shift"
    case leftControl = "left_control"
    case rightControl = "right_control"
    case leftOption = "left_option"
    case rightOption = "right_option"
    case leftCommand = "left_command"
    case rightCommand = "right_command"
    case fn = "fn"
    case rightMouseButton = "right_mouse_button"
    case centerMouseButton = "center_mouse_button"
    case mouseButton4 = "mouse_button_4"
    case mouseButton5 = "mouse_button_5"

    var keyCode: Int {
        switch self {
        case .alwaysActiveMode:
            return Int.min
        case .leftShift:
            return 56
        case .rightShift:
            return 60
        case .leftControl:
            return 59
        case .rightControl:
            return 62
        case .leftOption:
            return 58
        case .rightOption:
            return 61
        case .leftCommand:
            return 55
        case .rightCommand:
            return 54
        case .fn:
            return 63
        case .rightMouseButton:
            return -1  // Special value for mouse buttons
        case .centerMouseButton:
            return -2
        case .mouseButton4:
            return -3
        case .mouseButton5:
            return -4
        }
    }

    var displayName: String {
        switch self {
        case .alwaysActiveMode: return LocalizationService.shared.string("utility_keys.always_active_mode")
        case .leftShift: return LocalizationService.shared.string("utility_keys.left_shift")
        case .rightShift: return LocalizationService.shared.string("utility_keys.right_shift")
        case .leftControl: return LocalizationService.shared.string("utility_keys.left_control")
        case .rightControl: return LocalizationService.shared.string("utility_keys.right_control")
        case .leftOption: return LocalizationService.shared.string("utility_keys.left_option")
        case .rightOption: return LocalizationService.shared.string("utility_keys.right_option")
        case .leftCommand: return LocalizationService.shared.string("utility_keys.left_command")
        case .rightCommand: return LocalizationService.shared.string("utility_keys.right_command")
        case .fn: return LocalizationService.shared.string("utility_keys.fn")
        case .rightMouseButton: return LocalizationService.shared.string("utility_keys.right_mouse_button")
        case .centerMouseButton: return LocalizationService.shared.string("utility_keys.center_mouse_button")
        case .mouseButton4: return LocalizationService.shared.string("utility_keys.mouse_button_4")
        case .mouseButton5: return LocalizationService.shared.string("utility_keys.mouse_button_5")
        }
    }

    var id: String { self.rawValue }

    var isAlwaysActive: Bool { self == .alwaysActiveMode }

    // Conform to CustomStringConvertible
    var description: String {
        displayName
    }
}

extension UtilityKey {
    static var deactivationCandidates: [UtilityKey] {
        allCases.filter { !$0.isAlwaysActive }
    }

    // MARK: - Codable Implementation

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let utilityKey = UtilityKey(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown UtilityKey raw value: \(raw)"
            )
        }
        self = utilityKey
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
