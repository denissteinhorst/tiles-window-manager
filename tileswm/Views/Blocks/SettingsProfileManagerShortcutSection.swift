import SwiftUI
import AppKit

struct SettingsProfileManagerShortcutSection: View {
    @ObservedObject private var globalStore: GlobalStore
    @ObservedObject private var colorStore = ColorStore.shared
    @State private var isAppActive: Bool = NSApplication.shared.isActive

    @State private var managerShortcut: ProfileManagerShortcut?
    @State private var generalShortcut: ProfileManagerShortcut?

    init(globalStore: GlobalStore) {
        self.globalStore = globalStore
        _managerShortcut = State(initialValue: globalStore.global.profileManagerShortcut)
        _generalShortcut = State(initialValue: globalStore.global.generalSettingsShortcut)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("🟢Keyboard Shortcuts")
                .font(.system(size: 13, weight: .semibold))

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    ShortcutCaptureRow(
                        title: "🟢General Settings Shortcut",
                        description: "🟢Launch Settings on the General tab using a custom shortcut.",
                        shortcut: $generalShortcut,
                        placeholderTokens: placeholderTokens(for: DefaultConfiguration.generalSettingsShortcut),
                        isAppActive: isAppActive,
                        beginCapture: { EventTapManager.shared.beginGeneralSettingsShortcutCapture() },
                        endCapture: { EventTapManager.shared.endGeneralSettingsShortcutCapture() },
                        onShortcutCaptured: { shortcut in
                            globalStore.updateGeneralSettingsShortcut(shortcut)
                        },
                        onClear: {
                            generalShortcut = nil
                            globalStore.updateGeneralSettingsShortcut(nil)
                        }
                    )

                    Divider()
                        .padding(.vertical, 4)

                    ShortcutCaptureRow(
                        title: "🟢Profile Manager Shortcut",
                        description: "🟢Click the pencil to set a shortcut (needs a modifier + letter).",
                        shortcut: $managerShortcut,
                        placeholderTokens: placeholderTokens(for: DefaultConfiguration.profileManagerShortcut),
                        isAppActive: isAppActive,
                        beginCapture: { EventTapManager.shared.beginProfileManagerShortcutCapture() },
                        endCapture: { EventTapManager.shared.endProfileManagerShortcutCapture() },
                        onShortcutCaptured: { shortcut in
                            globalStore.updateProfileManagerShortcut(shortcut)
                        },
                        onClear: {
                            managerShortcut = nil
                            globalStore.updateProfileManagerShortcut(nil)
                        }
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .tint(colorStore.accentColor)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isAppActive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            isAppActive = false
        }
        .onChange(of: globalStore.global.profileManagerShortcut) { _, newValue in
            if managerShortcut != newValue {
                managerShortcut = newValue
            }
        }
        .onChange(of: globalStore.global.generalSettingsShortcut) { _, newValue in
            if generalShortcut != newValue {
                generalShortcut = newValue
            }
        }
    }

    private func placeholderTokens(for shortcut: ProfileManagerShortcut) -> [ShortcutCaptureRow.ShortcutToken] {
        ShortcutCaptureRow.buildTokens(modifiers: shortcut.modifiers, letter: shortcut.displayCharacterUppercased)
    }
}

// MARK: - Shortcut Capture Row
private struct ShortcutCaptureRow: View {
    struct ShortcutToken: Identifiable, Hashable {
        let id = UUID()
        let value: String
        let isPlus: Bool
    }

    @ObservedObject private var colorStore = ColorStore.shared
    @State private var isRecording = false
    @Binding var shortcut: ProfileManagerShortcut?

    let title: String
    let description: String
    let placeholderTokens: [ShortcutToken]
    let isAppActive: Bool
    let beginCapture: () -> Void
    let endCapture: () -> Void
    let onShortcutCaptured: (ProfileManagerShortcut) -> Void
    let onClear: () -> Void

    @State private var originalShortcut: ProfileManagerShortcut?
    @State private var liveModifiers: NSEvent.ModifierFlags = []
    @State private var liveKeyCode: UInt16? = nil
    @State private var validationMessage: String? = nil
    @State private var keyDownMonitor: Any?
    @State private var flagsMonitor: Any?

    init(
        title: String,
        description: String,
        shortcut: Binding<ProfileManagerShortcut?>,
        placeholderTokens: [ShortcutToken],
        isAppActive: Bool,
        beginCapture: @escaping () -> Void,
        endCapture: @escaping () -> Void,
        onShortcutCaptured: @escaping (ProfileManagerShortcut) -> Void,
        onClear: @escaping () -> Void
    ) {
        self.title = title
        self.description = description
        _shortcut = shortcut
        self.placeholderTokens = placeholderTokens
        self.isAppActive = isAppActive
        self.beginCapture = beginCapture
        self.endCapture = endCapture
        self.onShortcutCaptured = onShortcutCaptured
        self.onClear = onClear
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(Theme.Typography.sectionTitle)
                    Text(description)
                        .font(Theme.Typography.sectionBody)
                        .foregroundColor(.gray)
                        .frame(maxWidth: 380, alignment: .leading)
                                .padding(.top, -4)
                    if let validationMessage, isRecording {
                        Text(validationMessage)
                            .font(Theme.Typography.sectionBody)
                            .foregroundColor(.red)
                    }
                }
                Spacer()
                shortcutField
            }
        }
        .onChange(of: isRecording) { _, newValue in
            if newValue { startMonitoring() } else { stopMonitoring() }
        }
        .onChange(of: shortcut) { _, newValue in
            if !isRecording {
                originalShortcut = newValue
            }
        }
        .onDisappear { stopMonitoring() }
    }

    private var shortcutField: some View {
        HStack(spacing: 8) {
            fieldBox
            clearButton
        }
        .frame(minWidth: 260, alignment: .trailing)
    }

    private var fieldBox: some View {
        HStack(spacing: 6) {
            Group {
                if isRecording {
                    if liveTokens().isEmpty {
                        Text("🟢Listening…")
                            .foregroundColor(colorStore.accentColor)
                            .font(.system(size: 13, weight: .semibold))
                    } else {
                        tokenRow(tokens: liveTokens())
                    }
                } else if let shortcut {
                    tokenRow(tokens: Self.buildTokens(modifiers: shortcut.modifiers, letter: shortcut.displayCharacterUppercased))
                } else {
                    tokenRow(tokens: placeholderTokens, isPlaceholder: true)
                }
            }

            Button(action: toggleRecording) {
                Image(systemName: isRecording ? "xmark.circle.fill" : "pencil")
                    .symbolRenderingMode(.hierarchical)
                    .foregroundColor(isRecording ? .red : (isAppActive ? colorStore.accentColor : Color.secondary.opacity(0.6)))
                    .frame(width: 18, height: 18)
                    .padding(.horizontal, 2)
                    .contentShape(Rectangle())
                    .help(isRecording ? "🟢Cancel" : "🟢Edit Shortcut")
            }
            .buttonStyle(.plain)
            .onHoverShowPointer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isRecording ? (isAppActive ? colorStore.accentColor : Color.secondary.opacity(0.6)) : Color.gray.opacity(0.3), lineWidth: isRecording ? 2 : 1)
        )
        .background(Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var clearButton: some View {
        Button(action: clearShortcut) {
            Image(systemName: "trash")
                .symbolRenderingMode(.hierarchical)
                .foregroundColor(Color.secondary.opacity(shortcut == nil ? 0.35 : 0.7))
                .frame(width: 18, height: 18)
                .padding(.horizontal, 2)
                .contentShape(Rectangle())
                .help("🟢Remove Shortcut")
        }
        .buttonStyle(.plain)
        .disabled(shortcut == nil)
        .onHoverShowPointer()
    }

    private func toggleRecording() {
        if isRecording {
            cancelRecording()
        } else {
            beginRecording()
        }
    }

    private func beginRecording() {
        guard !isRecording else { return }
        isRecording = true
        originalShortcut = shortcut
        liveModifiers = []
        liveKeyCode = nil
        validationMessage = nil
        beginCapture()
        startMonitoring()
    }

    private func cancelRecording() {
        isRecording = false
        validationMessage = nil
        shortcut = originalShortcut
        endCapture()
        stopMonitoring()
    }

    private func clearShortcut() {
        if isRecording {
            cancelRecording()
        }
        shortcut = nil
        onClear()
    }

    private func handleShortcutCaptured(_ shortcut: ProfileManagerShortcut) {
        self.shortcut = shortcut
        originalShortcut = shortcut
        onShortcutCaptured(shortcut)
        isRecording = false
        endCapture()
        stopMonitoring()
    }

    private func startMonitoring() {
        stopMonitoring()
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            guard isRecording else { return event }
            liveModifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
            validationMessage = nil
            return event
        }
        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard isRecording else { return event }
            let keyCode = event.keyCode
            if keyCode == 53 { // ESC
                cancelRecording()
                return nil
            }
            if keyCode == 36 { return nil }
            if Self.isModifierKeyCode(keyCode) { return event }
            liveKeyCode = keyCode
            let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
            guard let chars = event.charactersIgnoringModifiers, !chars.isEmpty else { return event }
            if modifiers.isEmpty {
                validationMessage = "🟢Needs at least one modifier (cmd/shift/alt/ctrl)."
                NSSound.beep(); return nil
            }
            if Self.isBlockedShortcut(modifiers: modifiers, keyCode: keyCode) {
                validationMessage = "🟢This shortcut is reserved by macOS. Choose another."
                NSSound.beep(); return nil
            }
            let rawChar = String(chars.prefix(1))
            let shortcut = ProfileManagerShortcut(keyCode: keyCode, modifiers: modifiers, character: rawChar)
            handleShortcutCaptured(shortcut)
            return nil
        }
    }

    private func stopMonitoring() {
        if let keyDownMonitor {
            NSEvent.removeMonitor(keyDownMonitor)
        }
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
        }
        keyDownMonitor = nil
        flagsMonitor = nil
        liveModifiers = []
        liveKeyCode = nil
    }

    private func liveTokens() -> [ShortcutToken] {
        var letter: String?
        if let code = liveKeyCode, let mapped = ProfileManagerShortcut.keyCodeToString(code) {
            letter = mapped.uppercased()
        }
        return Self.buildTokens(modifiers: liveModifiers, letter: letter)
    }

    private func tokenRow(tokens: [ShortcutToken], isPlaceholder: Bool = false) -> some View {
        HStack(spacing: 4) {
            ForEach(tokens) { token in
                if token.isPlus {
                    Text(token.value)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary.opacity(isPlaceholder ? 0.25 : 0.6))
                } else {
                    Text(token.value)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(isPlaceholder ? Color.primary.opacity(0.05) : (isRecording ? (isAppActive ? colorStore.accentColor.opacity(0.18) : Color.secondary.opacity(0.15)) : Color.primary.opacity(0.08)))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(isPlaceholder ? Color.primary.opacity(0.15) : Color.primary.opacity(0.18), lineWidth: 1)
                        )
                        .foregroundColor(isPlaceholder ? Color.primary.opacity(0.35) : (isRecording ? (isAppActive ? colorStore.accentColor : Color.secondary) : .primary))
                }
            }
        }
    }

    static func buildTokens(modifiers: NSEvent.ModifierFlags, letter: String?) -> [ShortcutToken] {
        var parts: [String] = []
        if modifiers.contains(.command) { parts.append("⌘") }
        if modifiers.contains(.shift) { parts.append("⇧") }
        if modifiers.contains(.option) { parts.append("⌥") }
        if modifiers.contains(.control) { parts.append("⌃") }
        if let letter { parts.append(letter) }
        var tokens: [ShortcutToken] = []
        for (index, part) in parts.enumerated() {
            tokens.append(ShortcutToken(value: part, isPlus: false))
            if index < parts.count - 1 {
                tokens.append(ShortcutToken(value: "+", isPlus: true))
            }
        }
        return tokens
    }

    private static func isModifierKeyCode(_ code: UInt16) -> Bool {
        [55, 54, 58, 61, 59, 62, 56, 60].contains(code)
    }

    private static func isBlockedShortcut(modifiers: NSEvent.ModifierFlags, keyCode: UInt16) -> Bool {
        if keyCode == 53 && modifiers.contains(.command) && modifiers.contains(.option) { return true }
        if modifiers.contains(.command) {
            switch keyCode {
            case 12, 13, 4: // Q, W, H
                return true
            default:
                break
            }
        }
        return false
    }
}
