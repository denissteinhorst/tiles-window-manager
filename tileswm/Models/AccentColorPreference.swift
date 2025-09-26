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

    /// Concrete SwiftUI Color for the preference (system defers to the current macOS accent color via Color.accentColor).
    var color: Color {
        switch self {
        case .system: return Color.accentColor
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

    /// Native NSColor counterpart (used by ColorStore for AppKit contexts)
    var nsColor: NSColor {
        switch self {
        case .system: return NSColor.controlAccentColor
        case .blue: return .systemBlue
        case .purple: return .systemPurple
        case .pink: return .systemPink
        case .red: return .systemRed
        case .orange: return .systemOrange
        case .yellow: return .systemYellow
        case .green: return .systemGreen
        case .graphite: return .systemGray
        }
    }
}
