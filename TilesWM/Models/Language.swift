import Foundation

enum Language: String, CaseIterable, Identifiable, CustomStringConvertible, Codable {
    case english = "en"
    case german = "de"
    case spanish = "es"

    var id: String { self.rawValue }

    var displayName: String {
        switch self {
        case .english: return LocalizationService.shared.string("languages.english")
        case .german: return LocalizationService.shared.string("languages.german")
        case .spanish: return LocalizationService.shared.string("languages.spanish")
        }
    }

    // Conform to CustomStringConvertible
    var description: String {
        displayName
    }
}
