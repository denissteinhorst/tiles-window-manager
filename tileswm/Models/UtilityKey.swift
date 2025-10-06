import Foundation

enum UtilityKey: String, Codable, Equatable, CaseIterable, Identifiable, CustomStringConvertible {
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

    // Conform to CustomStringConvertible
    var description: String {
        displayName
    }
}
