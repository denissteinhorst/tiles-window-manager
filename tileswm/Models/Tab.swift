import Foundation

enum SettingsTab: String {
    case general
    case backup      // Formerly `profiles` – now represents Backup & Restore content
    case profiles    // New empty Profiles tab (placeholder for future content)
    case debug

    var title: String {
        switch self {
        case .general: return "🟢General"
        case .backup: return "🟢Backup"
        case .profiles: return "🟢Profiles"
        case .debug: return "🟢Debug"
        }
    }
}
