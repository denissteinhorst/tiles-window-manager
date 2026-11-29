// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

// Reusable inline editable text field used across profile lists
struct EditableProfileNameView: View {
    @Binding var text: String
    @Environment(\.colorScheme) private var colorScheme
    let onSubmit: () -> Void
    let onCancel: () -> Void

    private var hintText: String {
        LocalizationService.shared.string("profiles.rename_hint")
    }
    private let extraRightGlowPadding: CGFloat = 6

    private func measuredTextWidth(_ value: String) -> CGFloat {
        // Match the editor font used in CustomTextField
        let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        let size = (value as NSString).size(withAttributes: [.font: font])
        return ceil(size.width)
    }

    private func measuredHintWidth() -> CGFloat {
        let font = NSFont.systemFont(ofSize: 11)
        let size = (hintText as NSString).size(withAttributes: [.font: font])
        return ceil(size.width)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            // Expand intrinsic width so overlays (like glow) include the hint area, not just the text field
            Color.clear
                .frame(width: measuredTextWidth(text) + 8 + measuredHintWidth() + extraRightGlowPadding, height: 0)

            CustomTextField(text: $text, onSubmit: onSubmit, onCancel: onCancel)
                .frame(height: 24)

            // Inline hint that starts right after the typed text and moves as you type
            Text(hintText)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .offset(x: measuredTextWidth(text) + 8)
                .contentShape(Rectangle())
                .onTapGesture { onSubmit() }
                .help("Click to confirm name")
                .pointerOnHover()
                .allowsHitTesting(true)

            // Invisible overlay that consumes all taps to prevent propagation to parent views
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    // Do nothing - just consume the tap to prevent parent handlers from firing
                }
        }
        .frame(height: 24)
    }
}

struct CustomTextField: NSViewRepresentable {
    @Binding var text: String
    let onSubmit: () -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> NSTextField {
        let textField = NSTextField()
        textField.stringValue = text
        textField.delegate = context.coordinator
        textField.font = .systemFont(ofSize: 13, weight: .medium)
        textField.isBordered = false
        textField.drawsBackground = false
        textField.focusRingType = .none

        // Focus and select all text when the field is created
        context.coordinator.scheduleInitialFocusAndSelection(for: textField)

        return textField
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onSubmit: onSubmit, onCancel: onCancel)
    }

    class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        let onSubmit: () -> Void
        let onCancel: () -> Void
        private var didTriggerCancel = false

        init(text: Binding<String>, onSubmit: @escaping () -> Void, onCancel: @escaping () -> Void) {
            self.text = text
            self.onSubmit = onSubmit
            self.onCancel = onCancel
            super.init()
        }

        /// Schedule focus and select-all with retry logic to ensure it works reliably
        func scheduleInitialFocusAndSelection(for textField: NSTextField) {
            // Try multiple times with increasing delays to handle different layout timing scenarios
            attemptFocusAndSelection(for: textField, attempt: 0, maxAttempts: 8)
        }

        private func attemptFocusAndSelection(for textField: NSTextField, attempt: Int, maxAttempts: Int) {
            guard attempt < maxAttempts else { return }

            // Calculate delay: start immediately, then use exponential backoff
            let delay: TimeInterval = attempt == 0 ? 0 : TimeInterval(pow(1.5, Double(attempt - 1))) * 0.016

            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak textField] in
                guard let textField = textField else { return }

                // Check if we have a window and the field is still visible
                guard let window = textField.window, textField.superview != nil else {
                    // Window not ready, try again
                    self.attemptFocusAndSelection(for: textField, attempt: attempt + 1, maxAttempts: maxAttempts)
                    return
                }

                // Attempt to make first responder and select all
                let didBecomeFR = window.makeFirstResponder(textField)

                if didBecomeFR, let editor = textField.currentEditor() {
                    editor.selectAll(nil)
                    // Success! We're done
                } else if attempt < maxAttempts - 1 {
                    // Not successful yet, try again
                    self.attemptFocusAndSelection(for: textField, attempt: attempt + 1, maxAttempts: maxAttempts)
                }
            }
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let textField = obj.object as? NSTextField else { return }
            var current = textField.stringValue
            if current.count > Profile.maxNameLength {
                current = String(current.prefix(Profile.maxNameLength))
                textField.stringValue = current
            }
            text.wrappedValue = current
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            if didTriggerCancel {
                didTriggerCancel = false
                return
            }
            DispatchQueue.main.async { [weak self] in
                self?.onSubmit()
            }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            // Enter key -> confirm/submit
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                DispatchQueue.main.async { [weak self] in
                    self?.onSubmit()
                }
                return true
            }
            // ESC key -> cancel (consume so the window stays open)
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                didTriggerCancel = true
                DispatchQueue.main.async { [weak self] in
                    self?.onCancel()
                }
                return true
            }
            return false
        }
    }
}
