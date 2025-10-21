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

    // Shortcuts (profile cycling)
    static let previousProfileShortcut: KeyboardShortcut = .init(
        keyCode: 33,
        modifiers: [.command, .option],
        character: "["
    )

    static let nextProfileShortcut: KeyboardShortcut = .init(
        keyCode: 30,
        modifiers: [.command, .option],
        character: "]"
    )

    // Per Profile visual preferences
    static let accentColorPreference: AccentColorPreference = .system
    static let overlayOpacity: Double = 0.33        // Overlay brightness
    static let tileOverlayOpacity: Double = 0.15    // Highlight opacity

    // Always Active mode
    static let deactivationKey: UtilityKey? = nil

    // Onboarding
    static let suppressOnboarding: Bool = false

    // UI / Animations
    static let animationsDisabled: Bool = false
}
