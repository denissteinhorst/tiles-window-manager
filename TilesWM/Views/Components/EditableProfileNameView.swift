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

        // Reliable focus and selection handling with explicit QoS to avoid priority inversion
        DispatchQueue.main.async(qos: .userInteractive) {
            guard let window = textField.window else { return }
            window.makeFirstResponder(textField)
            if let editor = textField.currentEditor() {
                editor.selectAll(nil)
            }
        }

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
