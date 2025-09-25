import SwiftUI

struct DebugViewGlobalsObserver: View {
    @StateObject private var globalStore = GlobalStore.shared
    @Binding var cursorPosition: CursorPosition

    // Countdown state for visualizing the debounce delay while utility key is pressed
    @State private var debounceCountdownRemaining: Double? = nil
    @State private var debounceCountdownStart: Date? = nil
    @State private var debounceCountdownBase: Double = 0
    private let countdownTimer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private var globalProperties: [(String, String)] {
        let global = globalStore.global
        let props = NSMutableArray()

        // Add cursor position
        props.add(("Cursor Position", cursorPosition.description))

        // Cache the mirror reflection
        let mirror = Mirror(reflecting: global)
        mirror.children.forEach { child in
            if let label = child.label {
                let formattedLabel = formatPropertyLabel(label)
                var value = formatPropertyValue(child.value)
                if label == "debounceDelay" {
                    if let remaining = debounceCountdownRemaining {
                        value += String(format: " (%.2f)", max(remaining, 0.0))
                    }
                }
                props.add((formattedLabel, value))
            }
        }

        return (props as! [(String, String)]).sorted(by: { $0.0 < $1.0 })
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
            ForEach(globalProperties, id: \.0) { property in
                DebugGridCell(title: property.0, value: property.1)
                    .id(property.0)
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
        // Custom handling for the Profile Editor Shortcut so it appears as symbols separated by plus signs
        if let shortcut = value as? ProfileEditorShortcut {
            return formatShortcutDisplay(shortcut)
        }
        if let optionalShortcut = value as? ProfileEditorShortcut? { // Handle optional specifically
            if let s = optionalShortcut { return formatShortcutDisplay(s) }
            return "none"
        }
        switch value {
        case let optionalString as Optional<String>:
            return optionalString ?? "none"
        case is Bool:
            return String(describing: value)
        case let displayable as CustomStringConvertible:
            return displayable.description
        default:
            return String(describing: value)
        }
    }

    private func formatShortcutDisplay(_ shortcut: ProfileEditorShortcut) -> String {
        var parts: [String] = []
        let mods = shortcut.modifiers
        if mods.contains(.command) { parts.append("⌘") }
        if mods.contains(.shift) { parts.append("⇧") }
        if mods.contains(.option) { parts.append("⌥") }
        if mods.contains(.control) { parts.append("⌃") }
        if let key = shortcut.displayCharacterUppercased { parts.append(key) }
        return parts.joined(separator: " + ")
    }
}
