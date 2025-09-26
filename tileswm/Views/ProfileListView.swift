import SwiftUI

struct ProfileListView: View {
    @StateObject private var profileController = ProfileListViewController.shared
    @ObservedObject private var profileStore = ProfileStore.shared
    @State private var lastCreatedProfileId: UUID?

    var body: some View {
        VStack {
            if profileStore.profiles.isEmpty {
                EmptyStateView()
            } else {
                // Sort profiles: fully connected profiles first, then those with a disconnected monitor.
                let sortedProfiles = profileStore.profiles.sorted { lhs, rhs in
                    let aSelectable = lhs.monitors.allSatisfy { $0.isConnected }
                    let bSelectable = rhs.monitors.allSatisfy { $0.isConnected }
                    return (aSelectable == bSelectable) ? lhs.name < rhs.name : (aSelectable && !bSelectable)
                }

                ForEach(Array(sortedProfiles.enumerated()), id: \.element.id) { index, profile in
                    VStack(spacing: 0) {
                        ProfileRowView(
                            profile: profile,
                            onEdit: { _ in },
                            onDelete: profileController.deleteProfile,
                            controller: profileController,
                            autoEdit: profile.id == profileController.newProfileId
                        )
                        if index < sortedProfiles.count - 1 {
                            Divider()
                                .padding(.top, -4)
                                .padding(.bottom, 4)
                        }
                    }
                }
            }
        }
        .onReceive(profileController.$newProfileId) { newId in
            if newId != nil {
                lastCreatedProfileId = newId
            }
        }
    }
}

struct ProfileRowView: View {
    let profile: Profile
    let onEdit: (Profile) -> Void
    let onDelete: (Profile) -> Void

    @ObservedObject var controller: ProfileListViewController
    @Environment(\.colorScheme) private var colorScheme
    @State private var isDeletionActive = false
    @State private var fillProgress: CGFloat = 0
    @State private var deleteTimer: Timer?
    @State private var isCommandKeyPressed = false
    @State private var isEditing: Bool = false
    @State private var editingName: String
    let autoEdit: Bool

    init(profile: Profile, onEdit: @escaping (Profile) -> Void, onDelete: @escaping (Profile) -> Void, controller: ProfileListViewController, autoEdit: Bool = false) {
        self.profile = profile
        self.onEdit = onEdit
        self.onDelete = onDelete
        self.controller = controller
        self.autoEdit = autoEdit
        self._editingName = State(initialValue: profile.name)
        self._isEditing = State(initialValue: autoEdit)
    }

    var body: some View {
        let isSelectable = profile.monitors.allSatisfy { $0.isConnected }
        VStack(alignment: .leading, spacing: 4) {
            // Main row with aligned elements
            HStack(spacing: Theme.Padding.horizontal) {
                Image(systemName: profile.isActive ? "circle.fill" : "circle")
                    .foregroundColor(Theme.textColor(for: colorScheme))
                    .frame(width: 24, height: 24)

                if isEditing {
                    EditableProfileNameView(text: $editingName) {
                        submitProfileName()
                    }
                } else {
                    Text(profile.name)
                        .font(.system(size: 13, weight: .medium))
                        .frame(maxHeight: 24, alignment: .center)
                        .onTapGesture(count: 2) {
                            editingName = profile.name
                            isEditing = true
                        }
                }

                Spacer()

                // Trailing icons
                HStack(spacing: Theme.Padding.horizontal) {
                    editButton
                    deleteButton
                        .frame(height: 24)
                }
            }
            .frame(height: 24)
            .padding(.trailing, 6)

            // Monitors list
            if !profile.monitors.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(profile.monitors.enumerated()), id: \.element.device) { index, monitor in
                        HStack(spacing: 4) {
                            Text("\(index + 1): \(monitor.device)")
                            Circle()
                                .fill(monitor.isConnected ? Color.green : Color.red)
                                .frame(width: 3, height: 3)
                        }
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    }
                }
                .padding(.leading, 30)
                .padding(.top, -4)
            }
        }
        .padding(.top, -2)
        .padding(.bottom, 12)
        .contentShape(Rectangle())
        // Update tap gesture: only select if all monitors are connected.
        .onTapGesture {
            if isSelectable {
                controller.setActiveProfile(profile)
            }
        }
        // Dim view if not selectable.
        .opacity(isSelectable ? 1 : 0.50)
        .onHoverShowPointer()
        .onAppear {
            if autoEdit {
                isEditing = true
            }
            NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
                isCommandKeyPressed = event.modifierFlags.contains(.command)
                return event
            }
        }
        .onChange(of: autoEdit) { _, newValue in
            if newValue {
                isEditing = true
            }
        }
        .onReceive(controller.$shouldFinalizeEdits) { shouldFinalize in
            if shouldFinalize && isEditing {
                submitProfileName()
            }
        }
    }

    @ViewBuilder
    private var deleteButton: some View {
        ZStack {
            if isDeletionActive {
                Circle()
                    .stroke(Theme.textColor(for: colorScheme), lineWidth: 1.5)
                    .frame(width: 12, height: 12)
                    .padding(.trailing, 6)
                    .padding(.leading, 5)

                Circle()
                    .trim(from: 0, to: fillProgress)
                    .stroke(Theme.dangerColor, lineWidth: 1.5)
                    .frame(width: 12, height: 12)
                    .rotationEffect(.degrees(-90))
                    .padding(.trailing, 6)
                    .padding(.leading, 5)
            } else {
                HoverableIcon(
                    systemName: "trash",
                    tooltip: isCommandKeyPressed ? "Click to delete instantly" : "Hold for 2 seconds to delete Profile or hold ⌘ to delete instantly",
                    color: isCommandKeyPressed ? Theme.dangerColor : Theme.textColor(for: colorScheme)
                )
            }
        }
        .gesture(
            TapGesture()
                .modifiers(.command)
                .onEnded {
                    onDelete(profile)
                }
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if (!isDeletionActive && !isCommandKeyPressed) {
                        isDeletionActive = true
                        startDeletionTimer()
                    }
                }
                .onEnded { _ in
                    cancelDeletion()
                }
        )
    }

    @ViewBuilder
    private var editButton: some View {
        HoverableIcon(
            systemName: "slider.horizontal.3",
            tooltip: "Click to edit this Profile",
            color: Theme.textColor(for: colorScheme)
        )
        .frame(height: 24)
        .onTapGesture {
            ProfileEditorViewController.shared.showWindow(with: profile)
        }
    }

    private func startDeletionTimer() {
        fillProgress = 0
        deleteTimer?.invalidate()
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { timer in
            fillProgress += 0.01
            if (fillProgress >= 1.0) {
                timer.invalidate()
                onDelete(profile)
                isDeletionActive = false
                fillProgress = 0
            }
        }
    }

    private func cancelDeletion() {
        deleteTimer?.invalidate()
        deleteTimer = nil
        isDeletionActive = false
        fillProgress = 0
    }

    private func submitProfileName() {
        var updatedProfile = profile
        updatedProfile.name = editingName
        controller.updateProfile(updatedProfile)
        isEditing = false
    }
}

struct EditableProfileNameView: View {
    @Binding var text: String
    @Environment(\.colorScheme) private var colorScheme
    let onSubmit: () -> Void

    var body: some View {
        CustomTextField(text: $text, onSubmit: onSubmit)
            .frame(height: 24)
    }
}

struct CustomTextField: NSViewRepresentable {
    @Binding var text: String
    let onSubmit: () -> Void

    func makeNSView(context: Context) -> NSTextField {
        let textField = NSTextField()
        textField.stringValue = text
        textField.delegate = context.coordinator
        textField.font = .systemFont(ofSize: 13, weight: .medium)
        textField.isBordered = false
        textField.drawsBackground = false
        textField.focusRingType = .none

        // More reliable focus and selection handling
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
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
        Coordinator(text: $text, onSubmit: onSubmit)
    }

    class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        let onSubmit: () -> Void

        init(text: Binding<String>, onSubmit: @escaping () -> Void) {
            self.text = text
            self.onSubmit = onSubmit
            super.init()
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let textField = obj.object as? NSTextField else { return }
            text.wrappedValue = textField.stringValue
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            DispatchQueue.main.async { [weak self] in
                self?.onSubmit()
            }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                DispatchQueue.main.async { [weak self] in
                    self?.onSubmit()
                }
                return true
            }
            return false
        }
    }
}

struct EmptyStateView: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack {
            Text("🟢Click the ")
                .foregroundColor(.secondary)
            Image(systemName: "plus")
                .foregroundColor(.secondary)
            Text("🟢icon to add a Profile")
                .foregroundColor(.secondary)
        }
        .font(.system(size: 13))
        .frame(maxWidth: .infinity, alignment: .leading)
        .menuRowStyle()
    }
}
