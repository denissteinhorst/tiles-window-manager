import SwiftUI
import UniformTypeIdentifiers

struct ProfileListView: View {
    @StateObject private var profileController = ProfileListViewController.shared
    @ObservedObject private var profileStore = ProfileStore.shared
    @State private var lastCreatedProfileId: UUID?
    @State private var dragOverProfileId: UUID? = nil
    @State private var dragItem: Profile? = nil
    @State private var isDragging: Bool = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    if profileStore.profiles.isEmpty {
                        EmptyStateView()
                    } else {
                        // Use persisted ordering (already sorted by controller/store)
                        let orderedProfiles = profileStore.profiles.sorted { $0.order < $1.order }

                        ForEach(Array(orderedProfiles.enumerated()), id: \.element.id) { index, profile in
                            VStack(spacing: 0) {
                                // Animated placeholder gap BEFORE the target row when hovering a drop position
                                if dragOverProfileId == profile.id && dragItem != nil && dragItem?.id != profile.id {
                                    DragPlaceholder()
                                        .transition(.asymmetric(insertion: .opacity.combined(with: .scale), removal: .opacity))
                                }

                                ProfileRowView(
                                    profile: profile,
                                    onEdit: { _ in },
                                    onDelete: profileController.deleteProfile,
                                    controller: profileController,
                                    autoEdit: profile.id == profileController.newProfileId,
                                    dragItem: $dragItem,
                                    isDragging: $isDragging
                                )
                                .id(profile.id)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 2)
                                        .stroke(Color.accentColor.opacity(dragOverProfileId == profile.id ? 0.6 : 0), lineWidth: 1)
                                )
                                .opacity(dragItem?.id == profile.id && isDragging ? 0.55 : 1)
                                .scaleEffect(dragItem?.id == profile.id && isDragging ? 0.985 : 1)
                                .animation(.spring(response: 0.28, dampingFraction: 0.85), value: dragItem?.id == profile.id && isDragging)
                                .onDrop(of: [UTType.text], delegate: ProfileDropDelegate(
                                    target: profile,
                                    current: $dragItem,
                                    profiles: orderedProfiles,
                                    controller: profileController,
                                    dragOverProfileId: $dragOverProfileId,
                                    autoScroll: { targetId in
                                        guard let idx = orderedProfiles.firstIndex(where: { $0.id == targetId }) else { return }
                                        // Basic auto-scroll heuristic near top/bottom of list
                                        if idx < 2 {
                                            withAnimation { proxy.scrollTo(targetId, anchor: .top) }
                                        } else if idx > orderedProfiles.count - 3 {
                                            withAnimation { proxy.scrollTo(targetId, anchor: .bottom) }
                                        }
                                    }
                                ))

                                if index < orderedProfiles.count - 1 {
                                    Divider()
                                        .padding(.top, -4)
                                        .padding(.bottom, 4)
                                }
                            }
                        }
                    }
                }
                .animation(.spring(response: 0.32, dampingFraction: 0.86), value: dragOverProfileId)
                .padding(.vertical, 4)
            }
            .onChange(of: dragOverProfileId) { _, newValue in
                // Additional reactive auto-scroll if the placeholder appears close to boundaries
                guard let newValue = newValue else { return }
                let orderedProfiles = profileStore.profiles.sorted { $0.order < $1.order }
                if let idx = orderedProfiles.firstIndex(where: { $0.id == newValue }) {
                    if idx < 1 {
                        withAnimation { proxy.scrollTo(newValue, anchor: .top) }
                    } else if idx > orderedProfiles.count - 2 {
                        withAnimation { proxy.scrollTo(newValue, anchor: .bottom) }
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
    @Binding var dragItem: Profile?
    @Binding var isDragging: Bool
    @Environment(\.colorScheme) private var colorScheme
    @State private var isDeletionActive = false
    @State private var fillProgress: CGFloat = 0
    @State private var deleteTimer: Timer?
    @State private var isCommandKeyPressed = false
    @State private var isEditing: Bool = false
    @State private var editingName: String
    let autoEdit: Bool

    init(profile: Profile, onEdit: @escaping (Profile) -> Void, onDelete: @escaping (Profile) -> Void, controller: ProfileListViewController, autoEdit: Bool = false, dragItem: Binding<Profile?>, isDragging: Binding<Bool>) {
        self.profile = profile
        self.onEdit = onEdit
        self.onDelete = onDelete
        self.controller = controller
        self.autoEdit = autoEdit
        self._editingName = State(initialValue: profile.name)
        self._isEditing = State(initialValue: autoEdit)
        self._dragItem = dragItem
        self._isDragging = isDragging
    }

    var body: some View {
        let isSelectable = profile.monitors.allSatisfy { $0.isConnected }
        VStack(alignment: .leading, spacing: 4) {
            // Main row with aligned elements
            HStack(spacing: Theme.Padding.horizontal) {
                // Reorder handle (burger menu icon)
                // Drag handle with explicit gesture handling - ONLY this should allow dragging
                DragHandle(profile: profile, dragItem: $dragItem, isDragging: $isDragging)

                Image(systemName: profile.isActive ? "circle.fill" : "circle")
                    .foregroundColor(Theme.textColor(for: colorScheme))
                    .frame(width: 18, height: 18)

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
        .onTapGesture {
            if isSelectable && !isDragging {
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
        .onChange(of: dragItem?.id) { _, newValue in
            if newValue == nil { isDragging = false }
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

// MARK: - Drop Delegate for profile reordering

private struct ProfileDropDelegate: DropDelegate {
    let target: Profile
    @Binding var current: Profile?
    let profiles: [Profile]
    let controller: ProfileListViewController
    @Binding var dragOverProfileId: UUID?
    var autoScroll: (UUID) -> Void = { _ in }

    func dropEntered(info: DropInfo) {
        guard let current = current, current.id != target.id else { return }
        if let fromIndex = profiles.firstIndex(where: { $0.id == current.id }),
           let toIndex = profiles.firstIndex(where: { $0.id == target.id }) {
            if profiles[toIndex].id != current.id {
                controller.moveProfile(fromOffsets: IndexSet(integer: fromIndex), toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex)
            }
        }
        dragOverProfileId = target.id
        autoScroll(target.id)
    }

    func validateDrop(info: DropInfo) -> Bool { true }

    func performDrop(info: DropInfo) -> Bool {
        dragOverProfileId = nil
        current = nil
        autoScroll(target.id) // ensure final visibility
        return true
    }

    func dropExited(info: DropInfo) {
        dragOverProfileId = nil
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

// MARK: - Drag Placeholder Visual
private struct DragPlaceholder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .strokeBorder(Color.accentColor.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5,4]))
            .background(
                Color.accentColor.opacity(0.12)
                    .cornerRadius(4)
            )
            .frame(height: 14)
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .accessibilityHidden(true)
    }
}

// MARK: - Dedicated Drag Handle
private struct DragHandle: View {
    let profile: Profile
    @Binding var dragItem: Profile?
    @Binding var isDragging: Bool
    @State private var isPressed: Bool = false

    var body: some View {
        Image(systemName: "line.3.horizontal")
            .foregroundColor(isPressed ? .primary : .secondary)
            .frame(width: 24, height: 24, alignment: .center)
            .contentShape(Rectangle())
            .padding(.leading, 2)
            .help("Drag to reorder profiles")
            .scaleEffect(isPressed ? 0.9 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: isPressed)
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        isPressed = true
                    }
                    .onEnded { _ in
                        isPressed = false
                    }
            )
            .onDrag {
                dragItem = profile
                isDragging = true
                isPressed = true
                return NSItemProvider(object: profile.name as NSString)
            }
    }
}
