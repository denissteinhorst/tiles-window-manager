// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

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

    /// User visible localized description
    var description: String {
        switch self {
        case .system: return LocalizationService.shared.string("accent_colors.system")
        case .blue: return LocalizationService.shared.string("accent_colors.blue")
        case .purple: return LocalizationService.shared.string("accent_colors.purple")
        case .pink: return LocalizationService.shared.string("accent_colors.pink")
        case .red: return LocalizationService.shared.string("accent_colors.red")
        case .orange: return LocalizationService.shared.string("accent_colors.orange")
        case .yellow: return LocalizationService.shared.string("accent_colors.yellow")
        case .green: return LocalizationService.shared.string("accent_colors.green")
        case .graphite: return LocalizationService.shared.string("accent_colors.graphite")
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
