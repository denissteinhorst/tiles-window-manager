import SwiftUI
import AppKit

class ColorStore: ObservableObject {
    static let shared = ColorStore()

    // Published accent color derived from global settings
    @Published var accentColor: Color = Color.accentColor
    // NSColor counterpart for AppKit drawing contexts (sliders, custom cells)
    @Published var accentNSColor: NSColor = NSColor.controlAccentColor

    private var sourceColors: [String: Color] = [:]
    private var groupColors: [String: Color] = [:]

    private let predefinedColors: [Color] = [
        .blue, .green, .orange, .purple, .cyan, .mint, .indigo,
        .teal, .brown, Color(red: 0.5, green: 0.7, blue: 1.0),
        Color(red: 0.6, green: 0.4, blue: 0.7),
        Color(red: 0.4, green: 0.8, blue: 0.6),
        Color(red: 0.3, green: 0.7, blue: 0.9),  // Light blue
        Color(red: 0.2, green: 0.5, blue: 0.8),  // Medium blue
        Color(red: 0.1, green: 0.8, blue: 0.7),  // Turquoise
        Color(red: 0.5, green: 0.8, blue: 0.3),  // Lime green
        Color(red: 0.7, green: 0.9, blue: 0.2),  // Yellow-green
        Color(red: 0.4, green: 0.6, blue: 0.8),  // Steel blue
        Color(red: 0.6, green: 0.8, blue: 0.9),  // Baby blue
        Color(red: 0.3, green: 0.5, blue: 0.6),  // Slate
        Color(red: 0.5, green: 0.5, blue: 0.8),  // Periwinkle
        Color(red: 0.2, green: 0.7, blue: 0.5)   // Sea green
    ]
    // Dynamic system color used for generic source/group colorization when the literal string "System" is encountered.
    // Use the actual macOS controlAccentColor so visual language stays coherent.
    private var systemColor: Color = Color(NSColor.controlAccentColor)

    private var systemAccentObservation: Any?

    private init() {
        // Observe macOS accent color changes so .system preference updates live.
        systemAccentObservation = DistributedNotificationCenter.default.addObserver(
            forName: Notification.Name("AppleColorPreferencesChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            // Refresh dynamic system references
            let sys = NSColor.controlAccentColor
            self.systemColor = Color(sys)
            // Only update published accent if global preference is .system
            if GlobalStore.shared.settings.accentColorPreference == .system {
                self.accentNSColor = sys
                self.accentColor = Color(sys)
            }
        }
    }

    func colorForSource(_ source: String) -> Color {
        if source == "System" {
            return systemColor
        }

        if let color = sourceColors[source] {
            return color
        }
        let newColor = predefinedColors[sourceColors.count % predefinedColors.count]
        sourceColors[source] = newColor
        return newColor
    }

    func colorForGroup(_ group: String) -> Color {
        if let color = groupColors[group] {
            return color
        }
        let newColor = predefinedColors[groupColors.count % predefinedColors.count]
        groupColors[group] = newColor
        return newColor
    }

    // MARK: - Accent Color Management
    func updateAccentColor(for preference: AccentColorPreference) {
        let apply = { [weak self] in
            guard let self = self else { return }
            if preference == .system {
                let sys = NSColor.controlAccentColor
                self.accentNSColor = sys
                self.accentColor = sys.toColor()
            } else {
                self.accentNSColor = preference.nsColor
                self.accentColor = preference.color
            }
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }

    func applyActiveProfile(_ profile: Profile?) {
        // Kept for call sites; now uses global setting only
        updateAccentColor(for: GlobalStore.shared.settings.accentColorPreference)
    }
}

private extension NSColor {
    func toColor() -> Color { Color(self) }
}
