// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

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

    // Language - detect system language or fallback to English
    static let language: Language = detectSystemLanguage()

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

    /// Detects the system language and returns the matching Language enum case
    /// Falls back to English if the system language is not supported
    private static func detectSystemLanguage() -> Language {
        // Get the user's preferred languages from system preferences
        let preferredLanguages = Locale.preferredLanguages

        // Try to find a matching language from the preferred languages list
        for preferredLang in preferredLanguages {
            // Extract language code (e.g., "de" from "de-DE" or "en-US")
            let components = preferredLang.split(separator: "-")
            guard let languageCode = components.first else { continue }

            let langCodeString = String(languageCode)

            // Special handling for Chinese simplified
            if langCodeString == "zh" {
                // Check if it's simplified (Hans) or traditional (Hant)
                if preferredLang.contains("Hans") {
                    return .chineseSimplified
                }
                // We only support simplified Chinese, so skip traditional
                continue
            }

            // Try to match against our supported languages
            if let matchedLanguage = Language.allCases.first(where: { $0.rawValue == langCodeString }) {
                return matchedLanguage
            }
        }

        // If no match found in preferred languages, try current locale
        if let languageCode = Locale.current.language.languageCode?.identifier {
            // Special handling for Chinese
            if languageCode == "zh" {
                if Locale.current.identifier.contains("Hans") {
                    return .chineseSimplified
                }
            }

            if let matchedLanguage = Language.allCases.first(where: { $0.rawValue == languageCode }) {
                return matchedLanguage
            }
        }

        // Default to English if no supported language is detected
        return .english
    }
}
