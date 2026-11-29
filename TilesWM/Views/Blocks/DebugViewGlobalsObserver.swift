// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

struct DebugViewGlobalsObserver: View {
    @StateObject private var globalStore = GlobalStore.shared
    @Binding var cursorPosition: CursorPosition

    // Countdown state for visualizing the debounce delay while utility key is pressed
    @State private var debounceCountdownRemaining: Double? = nil
    @State private var debounceCountdownStart: Date? = nil
    @State private var debounceCountdownBase: Double = 0
    private let countdownTimer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private struct Property: Identifiable {
        let title: String
        let value: String
        let isCopyable: Bool
        var id: String { title }
    }

    private var globalProperties: [Property] {
        let global = globalStore.global
        var props: [Property] = []

        // Add cursor position
        props.append(Property(title: "Cursor Position", value: cursorPosition.description, isCopyable: false))

        // Cache the mirror reflection
        let mirror = Mirror(reflecting: global)
        mirror.children.forEach { child in
            if let label = child.label {
                let formattedLabel = formatPropertyLabel(label)
                var value: String
                if label == "currentActiveProfile" {
                    // Show the profile name instead of the UUID, if available
                    if let raw = unwrapOptional(child.value) as? String,
                       let uuid = UUID(uuidString: raw),
                       let profile = ProfileStore.shared.readProfile(byId: uuid) {
                        value = profile.name
                    } else {
                        value = "none"
                    }
                } else {
                    value = formatPropertyValue(child.value)
                }
                if label == "debounceDelay" {
                    if let remaining = debounceCountdownRemaining {
                        value += String(format: " (%.2f)", max(remaining, 0.0))
                    }
                }
                props.append(Property(title: formattedLabel, value: value, isCopyable: false))
            }
        }

        // Database path cell with copy capability
        let databasePath = DatabaseService.shared.databaseURL.path
        props.append(Property(title: "Database Path", value: databasePath, isCopyable: true))

        return props.sorted { $0.title < $1.title }
    }

    // Unwrap Optional values reflected via Mirror
    private func unwrapOptional(_ any: Any) -> Any? {
        let mirror = Mirror(reflecting: any)
        guard mirror.displayStyle == .optional else { return any }
        return mirror.children.first?.value
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
            ForEach(globalProperties) { property in
                DebugGridCell(
                    title: property.title,
                    value: property.value,
                    onCopy: property.isCopyable ? { copyToPasteboard(property.value) } : nil
                )
                .id(property.title)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .onReceive(countdownTimer) { _ in
            guard let start = debounceCountdownStart, debounceCountdownRemaining != nil else { return }
            let elapsed = Date().timeIntervalSince(start)
            let remaining = max(debounceCountdownBase - elapsed, 0)
            debounceCountdownRemaining = remaining
            if remaining <= 0 {
                // Schedule automatic reset shortly after reaching zero
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    // Only clear if not restarted meanwhile
                    if let currentStart = debounceCountdownStart, Date().timeIntervalSince(currentStart) >= debounceCountdownBase {
                        debounceCountdownRemaining = nil
                        debounceCountdownStart = nil
                    }
                }
            }
        }
        .onChange(of: globalStore.global.isUtilityKeyPressed) { _, isPressed in
            if isPressed {
                // Start / restart countdown
                debounceCountdownBase = globalStore.global.debounceDelay
                debounceCountdownStart = Date()
                debounceCountdownRemaining = debounceCountdownBase
            } else {
                // When released, let it finish counting down naturally if already at zero then clear quickly
                if let remaining = debounceCountdownRemaining, remaining > 0 {
                    // Keep showing until it naturally reaches zero (do nothing)
                } else {
                    // If already zero (or nil) clear sooner
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        debounceCountdownRemaining = nil
                        debounceCountdownStart = nil
                    }
                }
            }
        }

    }

    private func formatPropertyLabel(_ label: String) -> String {
        var result = ""
        for char in label {
            if char.isUppercase && !result.isEmpty {
                result.append(" ")
            }
            if result.isEmpty {
                result.append(char.uppercased())
            } else {
                result.append(char)
            }
        }
        return result
    }

    private func formatPropertyValue(_ value: Any) -> String {
        // Custom handling for profile cycling shortcuts so they appear as symbols separated by plus signs
        if let shortcut = value as? KeyboardShortcut {
            return formatShortcutDisplay(shortcut)
        }
        if let optionalShortcut = value as? KeyboardShortcut? { // Handle optional specifically
            if let s = optionalShortcut { return formatShortcutDisplay(s) }
            return "none"
        }
        switch value {
        case let optionalString as Optional<String>:
            let v = optionalString ?? ""
            return v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "none" : v
        case is Bool:
            return String(describing: value)
        case let displayable as CustomStringConvertible:
            return displayable.description
        default:
            return String(describing: value)
        }
    }

    private func formatShortcutDisplay(_ shortcut: KeyboardShortcut) -> String {
        var parts: [String] = []
        let mods = shortcut.modifiers
        if mods.contains(.command) { parts.append("⌘") }
        if mods.contains(.shift) { parts.append("⇧") }
        if mods.contains(.option) { parts.append("⌥") }
        if mods.contains(.control) { parts.append("⌃") }
        if let key = shortcut.displayCharacterUppercased { parts.append(key) }
        return parts.joined(separator: " + ")
    }

    private func copyToPasteboard(_ value: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(value, forType: .string)
        DebugStore.shared.addMessage(
            source: "DebugView",
            message: "Copied database path to clipboard",
            group: "Informal"
        )
    }
}
