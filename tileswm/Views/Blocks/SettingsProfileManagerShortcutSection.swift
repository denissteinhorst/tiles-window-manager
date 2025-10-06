import SwiftUI
import AppKit

struct SettingsProfileManagerShortcutSection: View {
    @ObservedObject private var globalStore: GlobalStore
    @ObservedObject private var profileController = ProfileListViewController.shared
    @ObservedObject private var debugStore = DebugStore.shared
    @ObservedObject private var colorStore = ColorStore.shared
    @State private var isAppActive: Bool = NSApplication.shared.isActive

    @State private var isRecording = false
    @State private var recordedShortcut: ProfileManagerShortcut?
    @State private var originalShortcut: ProfileManagerShortcut? = nil
    @State private var liveModifiers: NSEvent.ModifierFlags = []
    @State private var liveKeyCode: UInt16? = nil
    @State private var isCancelled = false
    @State private var validationMessage: String? = nil

    // Local event monitors
    @State private var keyDownMonitor: Any? = nil
    @State private var flagsMonitor: Any? = nil

    init(globalStore: GlobalStore) {
        self.globalStore = globalStore
        _recordedShortcut = State(initialValue: globalStore.global.profileManagerShortcut)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("🟢Profile Manager Shortcut")
                        .font(.headline)
                    Text("🟢Click the pencil to set a shortcut (needs a modifier + letter).")
                        .font(.footnote)
                        .foregroundColor(.gray)
                        .frame(maxWidth: 380, alignment: .leading)
                    if let validation = validationMessage, isRecording {
                        Text(validation)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }
                }
                Spacer()
                shortcutField
            }
        }
        .padding(16)
        .hairlineBorder()
        .padding(.horizontal, 16)
        .onChange(of: isRecording) { _, newValue in
            // Fallback safety: beginRecording/startMonitoring is usually called directly.
            if newValue { startMonitoring() } else { stopMonitoring() }
        }
        .onChange(of: globalStore.global.profileManagerShortcut) { _, newValue in
            // Sync local state if changed externally (e.g., reset button)
            if !isRecording {
                recordedShortcut = newValue
            }
        }
        .onDisappear { stopMonitoring() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isAppActive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            isAppActive = false
        }
    }
}

// MARK: - Main Interactive Field
private extension SettingsProfileManagerShortcutSection {
    var shortcutField: some View {
        HStack(spacing: 6) {
            if isRecording {
                if liveTokens().isEmpty {
                    Text("🟢Listening…")
                        .foregroundColor(colorStore.accentColor)
                        .font(.system(size: 13, weight: .semibold))
                } else {
                    tokenRow(tokens: liveTokens())
                }
            } else {
                if recordedShortcut != nil {
                    tokenRow(tokens: savedTokens())
                } else {
                    tokenRow(tokens: placeholderTokens(), isPlaceholder: true)
                }
            }
            Button(action: {
                if isRecording {
                    isRecording = false
                    validationMessage = nil
                    // Revert to original if user cancels via button
                    if let original = originalShortcut {
                        recordedShortcut = original
                    }
                    stopMonitoring()
                } else {
                    beginRecording()
                }
            }) {
                Image(systemName: isRecording ? "xmark.circle.fill" : "pencil")
                    .symbolRenderingMode(.hierarchical)
                    // Lose accent color when app/window is not focused
                    .foregroundColor(isRecording ? .red : (isAppActive ? colorStore.accentColor : Color.secondary.opacity(0.6)))
                    .frame(width: 18, height: 18)
                    .padding(.leading, 2)
                    .padding(.trailing, 2)
                    .contentShape(Rectangle())
                    .help(isRecording ? "Cancel" : "Edit Shortcut")
            }
            .buttonStyle(.plain)
            .onHoverShowPointer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                // Avoid accent border when inactive
                .stroke(isRecording ? (isAppActive ? colorStore.accentColor : Color.secondary.opacity(0.6)) : Color.gray.opacity(0.3), lineWidth: isRecording ? 2 : 1)
        )
        .background(Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .frame(minWidth: 260, alignment: .trailing)
    }
}

// MARK: - Actions & Monitoring
private extension SettingsProfileManagerShortcutSection {
    func beginRecording() {
        guard !isRecording else { return }
        isRecording = true
        isCancelled = false
        originalShortcut = recordedShortcut // keep original so ESC or cancel reverts
        liveModifiers = []
        liveKeyCode = nil
        validationMessage = nil
        EventTapManager.shared.beginProfileManagerShortcutCapture()
        startMonitoring() // ensure monitors active immediately
    }

    func handleShortcutCaptured(_ shortcut: ProfileManagerShortcut) {
        recordedShortcut = shortcut
        globalStore.updateProfileManagerShortcut(shortcut)
        isRecording = false
        EventTapManager.shared.endProfileManagerShortcutCapture()
    }

    func startMonitoring() {
        stopMonitoring() // Ensure clean state
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event -> NSEvent? in
            guard isRecording else { return event }
            liveModifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
            validationMessage = nil
            return event
        }
        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event -> NSEvent? in
            guard isRecording else { return event }
            let keyCode = event.keyCode
            if keyCode == 53 { // ESC
                isCancelled = true
                // Restore original shortcut (abort changes)
                if let original = originalShortcut {
                    recordedShortcut = original
                } else {
                    recordedShortcut = nil
                }
                // End recording cleanly and swallow event so window ESC handler doesn't close window.
                isRecording = false
                validationMessage = nil
                EventTapManager.shared.endProfileManagerShortcutCapture()
                stopMonitoring()
                return nil
            }
            if keyCode == 36 { return nil } // Return ignored
            if isModifierKeyCode(keyCode) { return event }
            liveKeyCode = keyCode
            let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
            if let chars = event.charactersIgnoringModifiers, !chars.isEmpty {
                if modifiers.isEmpty {
                    validationMessage = "Needs at least one modifier (cmd/shift/alt/ctrl)."
                    NSSound.beep(); return nil
                }
                if isBlockedShortcut(modifiers: modifiers, keyCode: keyCode) {
                    validationMessage = "This shortcut is reserved by macOS. Choose another."
                    NSSound.beep(); return nil
                }
                let rawChar = event.charactersIgnoringModifiers
                let shortcut = ProfileManagerShortcut(keyCode: keyCode, modifiers: modifiers, character: rawChar)
                handleShortcutCaptured(shortcut)
                return nil
            }
            return event
        }
    }

    func stopMonitoring() {
        if let m = keyDownMonitor { NSEvent.removeMonitor(m) }
        if let m = flagsMonitor { NSEvent.removeMonitor(m) }
        keyDownMonitor = nil
        flagsMonitor = nil
        liveModifiers = []
        liveKeyCode = nil
        if !isRecording { EventTapManager.shared.endProfileManagerShortcutCapture() }
    }
}

// MARK: - Validation Helpers
private extension SettingsProfileManagerShortcutSection {
    func isModifierKeyCode(_ code: UInt16) -> Bool {
        [55, 54, 58, 61, 59, 62, 56, 60].contains(code)
    }

    func isBlockedShortcut(modifiers: NSEvent.ModifierFlags, keyCode: UInt16) -> Bool {
        if keyCode == 53 && modifiers.contains(.command) && modifiers.contains(.option) { return true } // ⌥⌘⎋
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

// MARK: - Token Rendering
private extension SettingsProfileManagerShortcutSection {
    struct ShortcutToken: Identifiable, Hashable {
        let id = UUID()
        let value: String
        let isPlus: Bool
    }

    func tokenRow(tokens: [ShortcutToken], isPlaceholder: Bool = false) -> some View {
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
                                // When inactive, avoid accent background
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

    func placeholderTokens() -> [ShortcutToken] {
    [ShortcutToken(value: "⌘", isPlus: false),
     ShortcutToken(value: "+", isPlus: true),
     ShortcutToken(value: "⇧", isPlus: false),
     ShortcutToken(value: "+", isPlus: true),
     ShortcutToken(value: "D", isPlus: false)]
    }

    func savedTokens() -> [ShortcutToken] {
        guard let shortcut = recordedShortcut else { return [] }
        return buildTokens(mods: shortcut.modifiers, letter: shortcut.displayCharacterUppercased)
    }

    func liveTokens() -> [ShortcutToken] {
        var letter: String? = nil
        if let code = liveKeyCode, let mapped = ProfileManagerShortcut.keyCodeToString(code) {
            letter = mapped.uppercased() // fallback mapping; we don't have the stored model yet
        }
        return buildTokens(mods: liveModifiers, letter: letter)
    }

    func buildTokens(mods: NSEvent.ModifierFlags, letter: String?) -> [ShortcutToken] {
        var parts: [String] = []
        if mods.contains(.command) { parts.append("⌘") }
        if mods.contains(.shift) { parts.append("⇧") }
        if mods.contains(.option) { parts.append("⌥") }
        if mods.contains(.control) { parts.append("⌃") }
        if let letter { parts.append(letter) }
        var tokens: [ShortcutToken] = []
        for (i, part) in parts.enumerated() {
            tokens.append(ShortcutToken(value: part, isPlus: false))
            if i < parts.count - 1 { tokens.append(ShortcutToken(value: "+", isPlus: true)) }
        }
        return tokens
    }
}
