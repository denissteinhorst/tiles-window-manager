import SwiftUI
import UniformTypeIdentifiers

struct ProfileListView: View {
    @StateObject private var profileController = ProfileListViewController.shared
    @ObservedObject private var profileStore = ProfileStore.shared
    @State private var lastCreatedProfileId: UUID?
    @State private var dragItem: Profile? = nil
    @State private var isDragging: Bool = false
    @State private var dragOverSlotIndex: Int? = nil
    @State private var pendingReorderWorkItem: DispatchWorkItem?
    @State private var pendingReorderSlotIndex: Int?
    private let reorderDebounceInterval: TimeInterval = 0.12
    @State private var showUnavailable: Bool = false

    var body: some View {
    let orderedProfiles = profileStore.profiles.sorted { $0.order < $1.order }
    let availableIndices: [Int] = orderedProfiles.enumerated().compactMap { (idx, p) in isProfileOrientationCompatible(p).compatible ? idx : nil }
    let unavailableIndices: [Int] = orderedProfiles.enumerated().compactMap { (idx, p) in !isProfileOrientationCompatible(p).compatible ? idx : nil }

        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    if profileStore.profiles.isEmpty {
                        EmptyStateView()
                    } else {
                        // Header: Profiles + Add button
                        headerRow(title: "Profiles", trailing: AnyView(addProfileButton))

                        // Available profiles list (with drag/drop slots mapped to global indices)
                        ForEach(availableIndices.indices, id: \.self) { i in
                            let globalIndex = availableIndices[i]
                            let profile = orderedProfiles[globalIndex]

                            dropSlotView(for: globalIndex, orderedProfiles: orderedProfiles, proxy: proxy)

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
                            .opacity(dragItem?.id == profile.id && isDragging ? 0.55 : 1)
                            .scaleEffect(dragItem?.id == profile.id && isDragging ? 0.985 : 1)
                            .animation(.spring(response: 0.28, dampingFraction: 0.85), value: dragItem?.id == profile.id && isDragging)

                            // Divider only within available-visible rows
                            if i < availableIndices.count - 1 {
                                Divider()
                                    .padding(.vertical, 8)
                            }
                        }
                        // Final drop slot after last available item (maps to its next global index)
                        if let lastGlobal = availableIndices.last {
                            dropSlotView(for: lastGlobal + 1, orderedProfiles: orderedProfiles, proxy: proxy)
                        }

                        // Divider between available and unavailable sections with symmetric spacing
                        if !unavailableIndices.isEmpty {
                            Divider()
                                .padding(.top, -8) // compensate row bottom padding (16) to net 8 above
                                .padding(.bottom, 8)
                        }

                        // Unavailable section header, description and toggle
                        if !unavailableIndices.isEmpty {
                            UnavailableSectionHeader(showUnavailable: $showUnavailable)

                            if showUnavailable {
                                // Extra space from description to first disabled profile
                                VStack(spacing: 0) {
                                    ForEach(unavailableIndices.indices, id: \.self) { i in
                                        let globalIndex = unavailableIndices[i]
                                        let profile = orderedProfiles[globalIndex]

                                        // Read-only rows: drag handle visible but disabled; no editor button
                                        ProfileRowView(
                                            profile: profile,
                                            onEdit: { _ in },
                                            onDelete: profileController.deleteProfile,
                                            controller: profileController,
                                            autoEdit: false,
                                            dragItem: $dragItem,
                                            isDragging: $isDragging,
                                            isUnavailable: true
                                        )
                                        .id(profile.id)

                                        if i < unavailableIndices.count - 1 {
                                            Divider()
                                                .padding(.vertical, 8)
                                        }
                                    }
                                }
                                .padding(.top, 12) // increased padding from description to first disabled profile
                            }
                        }
                    }
                }
                .animation(.spring(response: 0.32, dampingFraction: 0.86), value: dragOverSlotIndex)
                .padding(.vertical, 4)
            }
            .onChange(of: dragOverSlotIndex) { _, newValue in
                guard let newValue = newValue else { return }
                autoScroll(to: newValue, in: proxy)
            }
        }
        .onReceive(profileController.$newProfileId) { newId in
            if newId != nil {
                lastCreatedProfileId = newId
            }
        }
        .onChange(of: dragItem?.id) { _, newValue in
            if newValue == nil {
                cancelPendingReorder()
                dragOverSlotIndex = nil
            }
        }
    }

    // MARK: - Section headers & controls
    @ViewBuilder
    private func headerRow(title: String, trailing: AnyView) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.secondary)
            Spacer()
            trailing
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
    }

    private var addProfileButton: some View {
        Button(action: { profileController.createProfile() }) {
            HStack(spacing: 4) {
                Image(systemName: "plus.circle")
                Text("Add Profile")
            }
            .font(.system(size: 11, weight: .medium))
        }
        .buttonStyle(.plain)
    }

    private var toggleUnavailableButton: some View {
        Button(action: { showUnavailable.toggle() }) {
            HStack(spacing: 4) {
                Image(systemName: showUnavailable ? "chevron.up" : "chevron.down")
                Text(showUnavailable ? "Hide" : "Show")
            }
            .font(.system(size: 11, weight: .medium))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func dropSlotView(for slotIndex: Int, orderedProfiles: [Profile], proxy: ScrollViewProxy) -> some View {
        DropSlotArea(
            isActive: dragOverSlotIndex == slotIndex,
            isEdgeSlot: slotIndex == 0 || slotIndex == orderedProfiles.count,
            isDragging: isDragging
        )
        .onDrop(of: [UTType.text], delegate: ProfileSlotDropDelegate(
            slotIndex: slotIndex,
            current: $dragItem,
            dragOverSlotIndex: $dragOverSlotIndex,
            autoScroll: { slot in
                autoScroll(to: slot, in: proxy)
            },
            scheduleReorder: { dragged, slot in
                scheduleReorder(for: dragged, targetSlot: slot)
            },
            commitReorder: { dragged, slot in
                commitReorder(for: dragged, targetSlot: slot)
            },
            cancelPendingReorder: { slot in
                cancelPendingReorder(matchingSlot: slot)
            }
        ))
    }

    private func autoScroll(to slot: Int, in proxy: ScrollViewProxy) {
        let orderedProfiles = profileStore.profiles.sorted { $0.order < $1.order }
        guard !orderedProfiles.isEmpty else { return }

        let clampedSlot = max(0, min(slot, orderedProfiles.count))

        if clampedSlot == 0 {
            if let firstId = orderedProfiles.first?.id {
                withAnimation { proxy.scrollTo(firstId, anchor: .top) }
            }
            return
        }

        if clampedSlot == orderedProfiles.count {
            if let lastId = orderedProfiles.last?.id {
                withAnimation { proxy.scrollTo(lastId, anchor: .bottom) }
            }
            return
        }

        let anchorId = orderedProfiles[clampedSlot].id
        if clampedSlot <= 1 {
            withAnimation { proxy.scrollTo(anchorId, anchor: .top) }
        } else if clampedSlot >= orderedProfiles.count - 1 {
            withAnimation { proxy.scrollTo(anchorId, anchor: .bottom) }
        } else {
            withAnimation { proxy.scrollTo(anchorId, anchor: .center) }
        }
    }

    private func scheduleReorder(for dragged: Profile, targetSlot: Int) {
        pendingReorderWorkItem?.cancel()
        pendingReorderSlotIndex = targetSlot

        let workItem = DispatchWorkItem { [draggedId = dragged.id, targetSlot] in
            performReorder(draggedId: draggedId, targetSlot: targetSlot)
        }

        pendingReorderWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + reorderDebounceInterval, execute: workItem)
    }

    private func commitReorder(for dragged: Profile, targetSlot: Int) {
        cancelPendingReorder()
        performReorder(draggedId: dragged.id, targetSlot: targetSlot)
    }

    private func cancelPendingReorder(matchingSlot targetSlot: Int? = nil) {
        if let targetSlot,
           let pendingTargetSlot = pendingReorderSlotIndex,
           targetSlot != pendingTargetSlot {
            return
        }
        pendingReorderWorkItem?.cancel()
        pendingReorderWorkItem = nil
        pendingReorderSlotIndex = nil
    }

    @MainActor
    private func performReorder(draggedId: UUID, targetSlot: Int) {
        let orderedProfiles = profileStore.profiles.sorted { $0.order < $1.order }
        guard let fromIndex = orderedProfiles.firstIndex(where: { $0.id == draggedId }) else { return }

        let clampedSlot = max(0, min(targetSlot, orderedProfiles.count))
        if clampedSlot == fromIndex || clampedSlot == fromIndex + 1 {
            pendingReorderSlotIndex = nil
            pendingReorderWorkItem = nil
            return
        }

        profileController.moveProfile(fromOffsets: IndexSet(integer: fromIndex), toOffset: clampedSlot)
        pendingReorderSlotIndex = nil
        pendingReorderWorkItem = nil
    }
}

// MARK: - Drop Delegate for slot-based reordering
private struct ProfileSlotDropDelegate: DropDelegate {
    let slotIndex: Int
    @Binding var current: Profile?
    @Binding var dragOverSlotIndex: Int?
    var autoScroll: (Int) -> Void = { _ in }
    var scheduleReorder: (Profile, Int) -> Void
    var commitReorder: (Profile, Int) -> Void
    var cancelPendingReorder: (Int?) -> Void

    func dropEntered(info: DropInfo) {
        guard let current = current else { return }
        if dragOverSlotIndex != slotIndex {
            dragOverSlotIndex = slotIndex
        }
        scheduleReorder(current, slotIndex)
        autoScroll(slotIndex)
    }

    func validateDrop(info: DropInfo) -> Bool { true }

    func performDrop(info: DropInfo) -> Bool {
        guard let current = current else {
            cancelPendingReorder(nil)
            dragOverSlotIndex = nil
            return false
        }

        cancelPendingReorder(nil)
        commitReorder(current, slotIndex)
        dragOverSlotIndex = nil
        self.current = nil
        autoScroll(slotIndex)
        return true
    }

    func dropExited(info: DropInfo) {
        if dragOverSlotIndex == slotIndex {
            dragOverSlotIndex = nil
        }
        cancelPendingReorder(slotIndex)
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
    var isUnavailable: Bool = false

    init(profile: Profile, onEdit: @escaping (Profile) -> Void, onDelete: @escaping (Profile) -> Void, controller: ProfileListViewController, autoEdit: Bool = false, dragItem: Binding<Profile?>, isDragging: Binding<Bool>, isUnavailable: Bool = false) {
        self.profile = profile
        self.onEdit = onEdit
        self.onDelete = onDelete
        self.controller = controller
        self.autoEdit = autoEdit
        self.isUnavailable = isUnavailable
        self._editingName = State(initialValue: profile.name)
        self._isEditing = State(initialValue: autoEdit)
        self._dragItem = dragItem
        self._isDragging = isDragging
    }

    var body: some View {
        let isSelectable = profile.monitors.allSatisfy { $0.isConnected }
        VStack(alignment: .leading, spacing: 6) {
            // Main row with aligned elements
            HStack(spacing: Theme.Padding.horizontal) {
                // Reorder handle (burger menu icon)
                // Drag handle with explicit gesture handling - ONLY this should allow dragging
                DragHandle(profile: profile, dragItem: $dragItem, isDragging: $isDragging, enabled: !isUnavailable)

                if isEditing {
                    EditableProfileNameView(text: $editingName) {
                        submitProfileName()
                    }
                } else {
                    // Show disabled state if orientation mismatches current displays
                    Text(profile.name)
                        .font(.system(size: 13, weight: .medium))
                        .frame(maxHeight: 24, alignment: .center)
                        .onTapGesture(count: 2) {
                            editingName = profile.name
                            isEditing = true
                        }
                        .foregroundColor(isUnavailable ? .secondary : Theme.textColor(for: colorScheme))
                }

                Spacer()

                // Trailing icons
                HStack(spacing: Theme.Padding.horizontal) {
                    if !isUnavailable { editButton }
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
                            HStack(spacing: 6) {
                                Text("🟢Monitor \(index + 1):")
                                    .fontWeight(.medium)
                                Text(monitor.device)
                            Circle()
                                .fill(monitor.isConnected ? Color.green : Color.red)
                                .frame(width: 3, height: 3)
                        }
                        .font(.system(size: 11))
                        .foregroundColor(isUnavailable ? .secondary : .secondary)
                    }
                }
                .padding(.leading, 30)
                .padding(.top, -2)
            }
        }
        .padding(.top, -2)
        .padding(.bottom, 16) // increased general padding between profiles
        .contentShape(Rectangle())
        .onTapGesture {
            // Block selection if orientation is incompatible
            let compatibility = isProfileOrientationCompatible(profile)
            if isSelectable && compatibility.compatible && !isDragging && !isUnavailable {
                controller.setActiveProfile(profile)
            }
        }
    // Keep full opacity; use color to indicate disabled state
    .opacity(1)
    .onHover { _ in }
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
    let slotIndex: Int
    @Binding var current: Profile?
    @Binding var dragOverSlotIndex: Int?
    var autoScroll: (Int) -> Void = { _ in }
    var scheduleReorder: (Profile, Int) -> Void
    var commitReorder: (Profile, Int) -> Void
    var cancelPendingReorder: (Int?) -> Void

    func dropEntered(info: DropInfo) {
        guard let current = current else { return }
        if dragOverSlotIndex != slotIndex {
            dragOverSlotIndex = slotIndex
            scheduleReorder(current, slotIndex)
            autoScroll(slotIndex)
        }
    }

    func validateDrop(info: DropInfo) -> Bool { true }

    func performDrop(info: DropInfo) -> Bool {
        guard let current = current else {
            cancelPendingReorder(nil)
            dragOverSlotIndex = nil
            return false
        }

        cancelPendingReorder(nil)
        commitReorder(current, slotIndex)
        dragOverSlotIndex = nil
        self.current = nil
        autoScroll(slotIndex)
        return true
    }

    func dropExited(info: DropInfo) {
        if dragOverSlotIndex == slotIndex {
            dragOverSlotIndex = nil
        }
        cancelPendingReorder(slotIndex)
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

// MARK: - Drop Slot Visuals
private struct DropSlotArea: View {
    let isActive: Bool
    let isEdgeSlot: Bool
    let isDragging: Bool

    var body: some View {
        ZStack {
            Color.clear
                .frame(height: isDragging ? (isEdgeSlot ? 20 : 14) : 0)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())

            if isActive {
                DragPlaceholder()
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale), removal: .opacity))
            }
        }
        .padding(.horizontal, 2)
        .accessibilityHidden(true)
    }
}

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
    var enabled: Bool = true

    var body: some View {
        Image(systemName: "line.3.horizontal")
            .foregroundColor(isPressed ? .primary : .secondary)
            .frame(width: 24, height: 24, alignment: .center)
            .contentShape(Rectangle())
            .padding(.leading, 2)
            .help(enabled ? "🟢Drag to reorder profiles" : "Reordering disabled for unavailable profile")
            .scaleEffect(isPressed ? 0.9 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: isPressed)
            .modifier(DragHandleModifier(enabled: enabled, onStart: {
                dragItem = profile
                isDragging = true
                isPressed = true
            }))
    }
}

// Helper modifier to conditionally attach drag gesture and onDrag
private struct DragHandleModifier: ViewModifier {
    let enabled: Bool
    let onStart: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in }
                        .onEnded { _ in }
                )
                .onDrag {
                    onStart()
                    return NSItemProvider(object: "drag" as NSString)
                }
        } else {
            content // no drag gestures
        }
    }
}

// MARK: - Unavailable Section Header and Description with toggle
private struct UnavailableSectionHeader: View {
    @Binding var showUnavailable: Bool
    @Environment(\.colorScheme) private var colorScheme
    @State private var availableWidth: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            // Title: same font size as toggle, primary color
            Text("🟢Unavailable Profiles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Theme.textColor(for: colorScheme))
            ZStack(alignment: .leading) {
                Color.clear
                    .frame(height: 0)
                    .background(
                        GeometryReader { proxy in
                            Color.clear.preference(key: AvailableWidthKey.self, value: proxy.size.width)
                        }
                    )

                HStack(alignment: .lastTextBaseline) {
                    Text("🟢Profiles may be unavailable if their saved monitor arrangement doesn't match your current displays, for example differing vertical alignment (top/center/bottom) or missing/renamed monitors.")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: max(0, availableWidth * 0.8), alignment: .leading)

                    Spacer(minLength: 8)

                    Button(action: { showUnavailable.toggle() }) {
                        HStack(spacing: 4) {
                            Image(systemName: showUnavailable ? "chevron.up" : "chevron.down")
                            Text(showUnavailable ? "🟢Hide" : "🟢Show")
                        }
                        .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .alignmentGuide(.lastTextBaseline) { d in d[.bottom] }
                }
            }
            .onPreferenceChange(AvailableWidthKey.self) { width in
                // Avoid multiple updates per frame by deferring to next runloop and only when changed meaningfully
                guard width > 0, abs(width - availableWidth) > 0.5 else { return }
                DispatchQueue.main.async {
                    self.availableWidth = width
                }
            }
        }
        .padding(.horizontal, 6)
    }
}

// Preference key to read available width for 80% description constraint
private struct AvailableWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
