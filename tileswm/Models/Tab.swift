import Foundation

enum SettingsTab: String {
    case general
    case profiles
    case debug

    var title: String {
        switch self {
        case .general: return "🟢General"
        case .profiles: return "🟢Profiles"
        case .debug: return "🟢Debug"
        }
    }
}
