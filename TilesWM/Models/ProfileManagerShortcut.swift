// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import AppKit

// Represents an app-defined keyboard shortcut (e.g. ⌘⇧D).
// Currently limited to modifier combinations plus a single key.
struct KeyboardShortcut: Codable, Equatable {
    var keyCode: UInt16            // Hardware key code
    // Store the raw value so we can encode/decode safely (NSEvent.ModifierFlags isn't Codable)
    private var modifiersRaw: UInt
    // The textual character captured from the user keyboard layout (without modifiers); optional for backward compatibility
    private var character: String?

    init(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, character: String? = nil) {
        let allowed: NSEvent.ModifierFlags = [.command, .shift, .option, .control]
        self.keyCode = keyCode
        self.modifiersRaw = modifiers.intersection(allowed).rawValue
        if let c = character, !c.isEmpty {
            // Store only first visible scalar (avoid dead-key combining artifacts)
            self.character = String(c.prefix(1))
        } else {
            self.character = nil
        }
    }

    var modifiers: NSEvent.ModifierFlags {
        let allowed: NSEvent.ModifierFlags = [.command, .shift, .option, .control]
        return NSEvent.ModifierFlags(rawValue: modifiersRaw).intersection(allowed)
    }

    // MARK: - Codable
    enum CodingKeys: String, CodingKey { case keyCode, modifiersRaw, character }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.keyCode = try container.decode(UInt16.self, forKey: .keyCode)
        self.modifiersRaw = try container.decode(UInt.self, forKey: .modifiersRaw)
        self.character = try? container.decodeIfPresent(String.self, forKey: .character)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(keyCode, forKey: .keyCode)
        try container.encode(modifiersRaw, forKey: .modifiersRaw)
        if let character = character { try container.encode(character, forKey: .character) }
    }

    // Human readable representation (e.g. ⌘⇧D)
    var displayString: String {
        var parts: [String] = []
        if modifiers.contains(.command) { parts.append("⌘") }
        if modifiers.contains(.shift) { parts.append("⇧") }
        if modifiers.contains(.option) { parts.append("⌥") }
        if modifiers.contains(.control) { parts.append("^") }
        parts.append(displayCharacterUppercased ?? "?")
        return parts.joined()
    }

    // Prefer stored character (user keyboard layout) over static mapping
    var displayCharacterUppercased: String? {
        if let c = character, !c.isEmpty {
            return c.uppercased(with: Locale.current)
        }
        return KeyboardShortcut.keyCodeToString(keyCode)?.uppercased()
    }

    static func == (lhs: KeyboardShortcut, rhs: KeyboardShortcut) -> Bool {
        lhs.keyCode == rhs.keyCode && lhs.modifiers == rhs.modifiers
    }

    // Basic mapping for common letter keys A-Z, Ö, etc.
    static func keyCodeToString(_ keyCode: UInt16) -> String? {
        switch keyCode {
        case 0: return "a"
        case 1: return "s"
        case 2: return "d"
        case 3: return "f"
        case 4: return "h"
        case 5: return "g"
        case 6: return "z"
        case 7: return "x"
        case 8: return "c"
        case 9: return "v"
        case 11: return "b"
        case 12: return "q"
        case 13: return "w"
        case 14: return "e"
        case 15: return "r"
        case 16: return "y"
        case 17: return "t"
        case 18: return "1"
        case 19: return "2"
        case 20: return "3"
        case 21: return "4"
        case 22: return "6"
        case 23: return "5"
        case 24: return "="
        case 25: return "9"
        case 26: return "7"
        case 27: return "-"
        case 28: return "8"
        case 29: return "0"
        case 30: return "]"
        case 31: return "o"
        case 32: return "u"
        case 33: return "["
        case 34: return "i"
        case 35: return "p"
        case 37: return "l"
        case 38: return "j"
        case 39: return "'" // On some ISO layouts this is Ö; we keep ANSI symbol for neutrality
        case 40: return "k"
        case 41: return ";"
        case 42: return "\\"
        case 43: return ","
        case 44: return "/"
        case 45: return "n"
        case 46: return "m"
        case 47: return "."
        case 50: return "`"
        default: return nil
        }
    }
}
