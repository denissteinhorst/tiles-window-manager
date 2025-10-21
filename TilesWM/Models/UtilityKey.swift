import Foundation

enum UtilityKey: String, Codable, Equatable, CaseIterable, Identifiable, CustomStringConvertible {
    case alwaysActiveMode = "🟢Always Active-Mode"
    case leftShift = "🟢Left Shift"
    case rightShift = "🟢Right Shift"
    case leftControl = "🟢Left Control"
    case rightControl = "🟢Right Control"
    case leftOption = "🟢Left Option"
    case rightOption = "🟢Right Option"
    case leftCommand = "🟢Left Command"
    case rightCommand = "🟢Right Command"
    case fn = "🟢Fn"
    case rightMouseButton = "🟢Right Mouse Button"
    case centerMouseButton = "🟢Middle Mouse Button"
    case mouseButton4 = "🟢Mouse Button 4"
    case mouseButton5 = "🟢Mouse Button 5"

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
        return self.rawValue
    }

    var id: String { self.rawValue }

    /// Indicates whether the utility key requires a physical modifier or mouse input.
    var requiresPhysicalInput: Bool { !isAlwaysActive }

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
        "Mouse Button 5": .mouseButton5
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
