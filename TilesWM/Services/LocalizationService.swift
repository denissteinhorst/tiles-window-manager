// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import Combine

/// Manages application localization with runtime language switching support
final class LocalizationService: ObservableObject {
    static let shared = LocalizationService()

    /// Published property to notify observers when language changes
    @Published private(set) var currentLanguage: Language = .english

    /// In-memory cache of localized strings for the current language
    private var strings: [String: Any] = [:]

    /// Fallback strings in English for missing keys
    private var fallbackStrings: [String: Any] = [:]

    /// Flag to prevent circular dependency during initialization
    private var isInitialized = false

    /// Flag to indicate if it's safe to use DebugStore
    private static var canUseDebugStore = false

    /// Cache of missing translation keys to prevent spam logging
    private var loggedMissingKeys = Set<String>()

    private init() {
        // Load English as both the active language and fallback
        loadLanguage(.english, asFallback: true)
        loadLanguage(.english, asFallback: false)
        isInitialized = true
    }

    /// Call this after DebugStore is fully initialized to enable debug logging
    static func enableDebugLogging() {
        canUseDebugStore = true
    }

    /// Safe logging that avoids circular dependency during initialization
    private func log(_ message: String) {
        if isInitialized && Self.canUseDebugStore {
            DebugStore.shared.addMessage(source: "LocalizationService", message: message, group: "Localization")
        } else {
            #if DEBUG
            print("LocalizationService: \(message)")
            #endif
        }
    }

    /// Sets the active language and loads its strings
    /// - Parameter language: The language to activate
    func setLanguage(_ language: Language) {
        guard language != currentLanguage else { return }

        loadLanguage(language, asFallback: false)
        currentLanguage = language

        // Clear the logged missing keys cache for the new language
        loggedMissingKeys.removeAll()

        // Notify observers of language change
        objectWillChange.send()
    }

    /// Retrieves a localized string with optional placeholder replacement
    /// - Parameters:
    ///   - key: The localization key (e.g., "window.settings.title")
    ///   - args: Variadic arguments to replace placeholders {0}, {1}, etc.
    /// - Returns: The localized string with placeholders replaced, or the key if not found
    func string(_ key: String, _ args: String...) -> String {
        let template = lookupString(key)

        guard !args.isEmpty else {
            return template
        }

        // Replace placeholders {0}, {1}, etc. with provided arguments
        var result = template
        for (index, arg) in args.enumerated() {
            result = result.replacingOccurrences(of: "{\(index)}", with: arg)
        }
        return result
    }

    /// Looks up a string in the current language, falling back to English if not found
    /// - Parameter key: The localization key (dot-separated path)
    /// - Returns: The localized string or the key itself if not found
    private func lookupString(_ key: String) -> String {
        let components = key.split(separator: ".").map(String.init)

        // Try current language first
        if let value = traverse(dictionary: strings, path: components) {
            return value
        }

        // Fallback to English
        if let value = traverse(dictionary: fallbackStrings, path: components) {
            // Only log missing translations once to prevent spam
            if !loggedMissingKeys.contains(key) {
                log("Missing translation for '\(key)' in \(currentLanguage.rawValue), using English fallback")
                loggedMissingKeys.insert(key)
            }
            return value
        }

        // No translation found at all - log only once
        if !loggedMissingKeys.contains(key) {
            log("❌ Missing translation key: '\(key)'")
            loggedMissingKeys.insert(key)
        }
        return key
    }

    /// Traverses a nested dictionary following a path of keys
    /// - Parameters:
    ///   - dictionary: The dictionary to traverse
    ///   - path: Array of keys forming the path
    /// - Returns: The string value if found, nil otherwise
    private func traverse(dictionary: [String: Any], path: [String]) -> String? {
        var current: Any = dictionary

        for component in path {
            guard let dict = current as? [String: Any],
                  let next = dict[component] else {
                return nil
            }
            current = next
        }

        return current as? String
    }

    /// Loads a language JSON file into memory
    /// - Parameters:
    ///   - language: The language to load
    ///   - asFallback: Whether to store as fallback strings (English)
    private func loadLanguage(_ language: Language, asFallback: Bool) {
        let filename = language.rawValue

        // Try to find the JSON file - first at root level, then in Locales subdirectory
        guard let url = Bundle.main.url(forResource: filename, withExtension: "json")
                     ?? Bundle.main.url(forResource: filename, withExtension: "json", subdirectory: "Locales") else {
            return
        }

        guard let data = try? Data(contentsOf: url) else {
            return
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }

        if asFallback {
            fallbackStrings = json
        } else {
            strings = json
        }
    }

    /// Validates JSON structure on load (useful for development)
    func validateCurrentLanguage() -> [String] {
        var errors: [String] = []

        func validateDictionary(_ dict: [String: Any], path: String = "") {
            for (key, value) in dict {
                let currentPath = path.isEmpty ? key : "\(path).\(key)"

                if let nestedDict = value as? [String: Any] {
                    validateDictionary(nestedDict, path: currentPath)
                } else if let stringValue = value as? String {
                    // Check for malformed placeholders
                    let placeholderPattern = #"\{\d+\}"#
                    if let regex = try? NSRegularExpression(pattern: placeholderPattern),
                       regex.numberOfMatches(in: stringValue, range: NSRange(stringValue.startIndex..., in: stringValue)) > 0 {
                        // Valid placeholder found
                    }
                } else {
                    errors.append("Invalid value type at '\(currentPath)': expected String or Dictionary")
                }
            }
        }

        validateDictionary(strings)
        return errors
    }
}

// MARK: - Convenience Extensions

extension LocalizationService {
    /// Shorthand for common UI strings
    struct UI {
        static func button(_ key: String) -> String {
            LocalizationService.shared.string("common.buttons.\(key)")
        }

        static func action(_ key: String) -> String {
            LocalizationService.shared.string("common.actions.\(key)")
        }

        static func status(_ key: String) -> String {
            LocalizationService.shared.string("common.status.\(key)")
        }
    }
}
