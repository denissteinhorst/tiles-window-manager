import Foundation

/// Central place to define the default configuration values used when the
/// user presses the "Reset Settings" button in the Settings view. Adjusting
/// any value here automatically propagates to the reset behavior.
struct DefaultConfiguration {
    // Global / Input
    static let utilityKey: UtilityKey = .leftShift
    static let debounceDelay: Double = 0.33
    static let debugMode: Bool = false
    static let basicDebugMode: Bool = false

    // Language
    static let language: Language = .english

    // Shortcuts (profile manager & general settings)
    static let profileManagerShortcut: ProfileManagerShortcut = .init(
        keyCode: 2,
        modifiers: [.command, .shift],
        character: "d"
    )

    static let generalSettingsShortcut: ProfileManagerShortcut = .init(
        keyCode: 3,
        modifiers: [.command, .shift],
        character: "f"
    )

    // Per Profile visual preferences
    static let accentColorPreference: AccentColorPreference = .system
    static let overlayOpacity: Double = 0.33        // Overlay brightness
    static let tileOverlayOpacity: Double = 0.15    // Highlight opacity

    // Onboarding
    static let suppressOnboarding: Bool = false

    // UI / Animations
    static let animationsDisabled: Bool = false
}
