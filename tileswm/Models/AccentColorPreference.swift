import SwiftUI

/// Represents user selectable accent color preferences.
/// Stored per Profile and drives the app wide accent color via `ColorStore`.
enum AccentColorPreference: String, Codable, CaseIterable, Identifiable, CustomStringConvertible, Hashable {
    case system
    case blue
    case purple
    case pink
    case red
    case orange
    case yellow
    case green
    case graphite

    var id: String { rawValue }

    /// User visible (still prefixed with 🟢 for later localization targeting as requested)
    var description: String {
        switch self {
        case .system: return "🟢System"
        case .blue: return "🟢Blue"
        case .purple: return "🟢Purple"
        case .pink: return "🟢Pink"
        case .red: return "🟢Red"
        case .orange: return "🟢Orange"
        case .yellow: return "🟢Yellow"
        case .green: return "🟢Green"
        case .graphite: return "🟢Graphite"
        }
    }

    /// Raw hex code (without #) for each custom color option.
    /// Values provided by user request. We intentionally keep case names stable (e.g. `.purple`) for backward compatibility
    /// while mapping to the requested violet hex.
    var hex: String? { // nil for system (use macOS accent)
        switch self {
        case .system: return nil
        case .blue: return "037aff"
        case .purple: return "a550a7" // user provided violet
        case .pink: return "f84f9e"
        case .red: return "ff5257"
        case .orange: return "f6831b"
        case .yellow: return "ffc600"
        case .green: return "62ba46"
        case .graphite: return "8b8b8c"
        }
    }

    /// Concrete SwiftUI Color for the preference (system uses current controlAccentColor at runtime via ColorStore).
    var color: Color {
        if let hex = hex { return Color(hex: hex) }
        return Color.accentColor
    }
}
