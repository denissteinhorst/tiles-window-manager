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
        case .alwaysActiveMode: return "🟢Always Active-Mode"
        case .leftShift: return "🟢Left Shift"
        case .rightShift: return "🟢Right Shift"
        case .leftControl: return "🟢Left Control"
        case .rightControl: return "🟢Right Control"
        case .leftOption: return "🟢Left Option"
        case .rightOption: return "🟢Right Option"
        case .leftCommand: return "🟢Left Command"
        case .rightCommand: return "🟢Right Command"
        case .fn: return "🟢Fn"
        case .rightMouseButton: return "🟢Right Mouse Button"
        case .centerMouseButton: return "🟢Middle Mouse Button"
        case .mouseButton4: return "🟢Mouse Button 4"
        case .mouseButton5: return "🟢Mouse Button 5"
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

    // Legacy persisted values (pre-emoji prefix) mapped to current cases.
    private static let legacyRawValueMap: [String: UtilityKey] = [
        // Original non-emoji values (oldest)
        "Always Active-Mode": .alwaysActiveMode,
        "Always Active Mode": .alwaysActiveMode,
        "Left Shift": .leftShift,
        "Right Shift": .rightShift,
        "Left Control": .leftControl,
        "Right Control": .rightControl,
        "Left Option": .leftOption,
        "Right Option": .rightOption,
        "Left Command": .leftCommand,
        "Right Command": .rightCommand,
        "Fn": .fn,
        "Right Mouse Button": .rightMouseButton,
        "Middle Mouse Button": .centerMouseButton,
        "Mouse Button 4": .mouseButton4,
        "Mouse Button 5": .mouseButton5,
        // Emoji-prefixed values (previous version)
        "🟢Always Active-Mode": .alwaysActiveMode,
        "🟢Left Shift": .leftShift,
        "🟢Right Shift": .rightShift,
        "🟢Left Control": .leftControl,
        "🟢Right Control": .rightControl,
        "🟢Left Option": .leftOption,
        "🟢Right Option": .rightOption,
        "🟢Left Command": .leftCommand,
        "🟢Right Command": .rightCommand,
        "🟢Fn": .fn,
        "🟢Right Mouse Button": .rightMouseButton,
        "🟢Middle Mouse Button": .centerMouseButton,
        "🟢Mouse Button 4": .mouseButton4,
        "🟢Mouse Button 5": .mouseButton5
    ]

    static func fromPersistedString(_ value: String?) -> UtilityKey? {
        guard let value else { return nil }
        if let exact = UtilityKey(rawValue: value) { return exact }
        return legacyRawValueMap[value]
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if let resolved = UtilityKey.fromPersistedString(raw) {
            self = resolved
            return
        }
        throw DecodingError.dataCorruptedError(
            in: container,
            debugDescription: "Unknown UtilityKey raw value: \(raw)"
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
