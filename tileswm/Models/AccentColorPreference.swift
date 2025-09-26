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

    /// Map to SwiftUI Color (system accent fallback when `.system`).
    var color: Color {
        switch self {
        case .system: return Color.accentColor // Will be replaced at runtime by environment if overridden
        case .blue: return .blue
        case .purple: return .purple
        case .pink: return .pink
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .graphite: return .gray
        }
    }
}
