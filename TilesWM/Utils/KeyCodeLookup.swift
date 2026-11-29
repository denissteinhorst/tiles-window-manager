// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import Carbon

/// Utility for resolving hardware key codes for characters on the current keyboard layout.
/// This is needed because hard-coded key codes (e.g. 39 for Ö on ISO keyboards) are not
/// portable across all user layouts (ANSI / different languages). By resolving at runtime
/// we ensure the default shortcut after a reset actually matches the physical key the
/// user expects to press.
enum KeyCodeLookup {
    /// Attempts to find the key code that produces the given (lowercased) character without modifiers.
    /// - Parameter character: The desired printable character (case-insensitive).
    /// - Returns: The key code if found, else nil.
    static func keyCode(for character: Character) -> UInt16? {
        let target = String(character).lowercased()

      guard let inputSource = TISCopyCurrentKeyboardLayoutInputSource()?.takeUnretainedValue(),
          let ptr = TISGetInputSourceProperty(inputSource, kTISPropertyUnicodeKeyLayoutData) else {
            return nil
        }
      let cfData = unsafeBitCast(ptr, to: CFData.self)
      guard let dataPtr = CFDataGetBytePtr(cfData) else { return nil }

      // Rebind memory safely to UCKeyboardLayout
      let layout: UnsafePointer<UCKeyboardLayout> = dataPtr.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { $0 }
        var deadKeyState: UInt32 = 0

        for keyCode in 0..<128 { // Reasonable scan range
            var chars: [UniChar] = Array(repeating: 0, count: 4)
            var length: Int = 0
            let modifiers: UInt32 = 0 // unmodified character form
            let result = UCKeyTranslate(
                layout,
                UInt16(keyCode),
                UInt16(kUCKeyActionDisplay),
                modifiers >> 8,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                chars.count,
                &length,
                &chars
            )
            if result == noErr, length > 0 {
                let produced = String(utf16CodeUnits: chars, count: length).lowercased()
                // Some keys may produce multi-char sequences (dead keys); take first scalar
                if let first = produced.first, String(first) == target {
                    return UInt16(keyCode)
                }
            }
        }
        return nil
    }
}
