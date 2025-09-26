import Foundation

enum Language: String, CaseIterable, Identifiable, CustomStringConvertible, Codable {
    case english = "en"
    case german = "de"
    case spanish = "es"

    var id: String { self.rawValue }

    var displayName: String {
        switch self {
        case .english: return "🟢English"
        case .german: return "🟢Deutsch"
        case .spanish: return "🟢Español"
        }
    }

    // Conform to CustomStringConvertible
    var description: String {
        displayName
    }
}
