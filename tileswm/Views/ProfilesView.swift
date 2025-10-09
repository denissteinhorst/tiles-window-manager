import SwiftUI
import UniformTypeIdentifiers
import AppKit

struct ProfilesView: View {
    @ObservedObject var controller: ProfileListViewController
    @ObservedObject private var profileStore = ProfileStore.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var keyMonitor: Any?
    // Deferred add profile state
    @State private var isAddInProgress = false
    @State private var addFillProgress: CGFloat = 0
    @State private var addTimer: Timer?
    // Drag reorder state
    @State private var dragItem: Profile? = nil
    @State private var dragOverId: UUID? = nil
    // Unavailable section collapse toggle
    @State private var showUnavailable: Bool = false
    // Reset profile confirmation state
    @State private var profilePendingReset: Profile?
    @State private var showResetProfileModal = false

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 12) {
                header
                content
                Spacer(minLength: 0)
                // Bottom hint
                Text("🟢Tip: Double click a profile name to rename it.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 4)
            }
            .padding(16)

            if let pendingProfile = profilePendingReset, showResetProfileModal {
                ResetProfileModal(
                    showModal: $showResetProfileModal,
                    profileName: pendingProfile.name
                ) {
                    controller.resetProfile(pendingProfile)
                    profilePendingReset = nil
                } onCancel: {
                    profilePendingReset = nil
                }
                .zIndex(1)
            }
        }
        .onAppear { installKeyMonitor() }
        .onDisappear { removeKeyMonitor() }
        .onChange(of: showResetProfileModal) { _, isPresented in
            if !isPresented {
                profilePendingReset = nil
            }
        }
    }

    private var header: some View {
        HStack {
            Text("🟢Profiles")
                .font(.headline).bold()
            Spacer()
            Button(action: { AutoMappingFlowController.shared.begin() }) {
                HStack(spacing: 6) {
                    Image(systemName: "plus.square.on.square")
                    Text("🟢Add Profile (Auto Mapping)")
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("🟢Add Profile (Auto Mapping)")
            }
            .keyboardShortcut(.init("n"), modifiers: [.command, .option])
            .help("🟢Create a profile from current window positions – ⌥⌘N")
            Button(action: beginDeferredAddProfile) {
                HStack(spacing: 6) {
                    // Swap the plus icon for a progress ring while adding; keeps button width stable.
                    if isAddInProgress {
                        RingProgressView(progress: addFillProgress)
                    } else {
                        Image(systemName: "plus")
                    }
                    Text("🟢Add Profile")
                        .opacity(isAddInProgress ? 0.55 : 1)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("🟢Add Profile")
            }
            .disabled(isAddInProgress)
            .keyboardShortcut(.init("n"), modifiers: [.command])
            .help(isAddInProgress ? "🟢Preparing to add profile…" : "🟢Click to add (hold disabled while animating) – ⌘N for instant add")
        }
        .padding(.horizontal, 4)
    }

    private var content: some View {
        Group {
            if profileStore.profiles.isEmpty {
                VStack(spacing: 8) {
                    Text("🟢No profiles yet")
                        .font(.headline)
                    Text("🟢Click 'Add Profile' to create your first profile or import your profiles from a Backup.")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            let ordered = profileStore.profiles.sorted { $0.order < $1.order }
                            let available = ordered.filter { isProfileOrientationCompatible($0).compatible }
                            let unavailable = ordered.filter { !isProfileOrientationCompatible($0).compatible }

                            // Available Profiles (reorderable)
                            ForEach(available) { profile in
                                if dragOverId == profile.id && dragItem?.id != profile.id {
                                    ProfileDragPlaceholder()
                                        .transition(.opacity.combined(with: .scale))
                                }

                                ProfileManagerRow(
                                    profile: profile,
                                    controller: controller,
                                    autoEdit: profile.id == controller.newProfileId,
                                    dragItem: $dragItem,
                                    dragOverId: $dragOverId,
                                    onRequestReset: { presentResetProfileModal(for: $0) }
                                )
                                .id(profile.id)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(ColorStore.shared.accentColor.opacity(dragOverId == profile.id ? 0.55 : 0), lineWidth: 1)
                                )
                                .onDrop(of: [UTType.text], delegate: ProfileReorderDropDelegate(
                                    target: profile,
                                    profiles: ordered,
                                    controller: controller,
                                    dragItem: $dragItem,
                                    dragOverId: $dragOverId
                                ))
                            }

                            // Divider between available and unavailable sections
                            if !unavailable.isEmpty {
                                Divider()
                                    .padding(.vertical, 8)
                            }

                            // Unavailable Profiles header + description + toggle
                            if !unavailable.isEmpty {
                                UnavailableSectionHeader(showUnavailable: $showUnavailable)

                                if showUnavailable {
                                    VStack(spacing: 0) {
                                        ForEach(unavailable) { profile in
                                            ProfileManagerRow(
                                                profile: profile,
                                                controller: controller,
                                                autoEdit: false,
                                                dragItem: $dragItem,
                                                dragOverId: $dragOverId,
                                                isUnavailable: true,
                                                onRequestReset: { presentResetProfileModal(for: $0) }
                                            )
                                            .id(profile.id)
                                        }
                                    }
                                    .padding(.top, 12) // extra space from description to first disabled profile
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .animation(nil, value: dragOverId)
                    }
                    .onChange(of: controller.newProfileId) { _, newValue in
                        guard let newId = newValue else { return }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                proxy.scrollTo(newId, anchor: .center)
                            }
                        }
                    }
                    .onChange(of: controller.activeProfileId) { _, newActive in
                        guard let activeId = newActive else { return }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                proxy.scrollTo(activeId, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
    }

    private func addProfile() { controller.createProfile() }

    private func presentResetProfileModal(for profile: Profile) {
        controller.finalizeEdits()
        profilePendingReset = profile
        showResetProfileModal = true
    }

    // MARK: - Deferred Add Logic
    private func beginDeferredAddProfile() {
        guard !isAddInProgress else { return }
        isAddInProgress = true
        addFillProgress = 0
        addTimer?.invalidate()
        // Fill over ~0.45s to give layout time and avoid rapid bursts causing focus bridge churn
        addTimer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { timer in
            let increment: CGFloat = 0.02 / 0.45 // normalized per tick
            addFillProgress += increment
            if addFillProgress >= 1 {
                timer.invalidate()
                commitDeferredAdd()
            }
        }
    }

    private func commitDeferredAdd() {
        controller.createProfile()
        // Small post-create cooldown to prevent immediate re-trigger during layout
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            resetDeferredAddState()
        }
    }

    private func resetDeferredAddState() {
        addTimer?.invalidate(); addTimer = nil
        addFillProgress = 0
        isAddInProgress = false
    }

    // MARK: - Progress Ring View (Add Button)
    private struct RingProgressView: View {
        let progress: CGFloat
        var body: some View {
            ZStack {
                Circle()
                    .stroke(Color.secondary.opacity(0.25), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: min(max(progress, 0), 1))
                    .stroke(ColorStore.shared.accentColor, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 14, height: 14)
        }
    }

    // MARK: - Key Handling
    private func installKeyMonitor() {
        // Avoid duplicates
        if keyMonitor != nil { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Only react to Tab (keyCode 48) when no modifiers except maybe shift (ignore for forward cycling)
            if event.keyCode == 48 { // Tab
                // Ignore if command/option/control pressed (let system shortcuts pass through)
                let disallowed: NSEvent.ModifierFlags = [.command, .option, .control]
                if event.modifierFlags.intersection(disallowed).isEmpty {
                    // Cycle forward regardless of shift; could add reverse on shift if desired
                    controller.advanceActiveProfile()
                    return nil // consume
                }
            }
            return event
        }
    }

    private func removeKeyMonitor() {
        if let monitor = keyMonitor { NSEvent.removeMonitor(monitor); keyMonitor = nil }
    }
}

private struct ProfileManagerRow: View {
    let profile: Profile
    @ObservedObject var controller: ProfileListViewController
    @Binding var dragItem: Profile?
    @Binding var dragOverId: UUID?
    @Environment(\.colorScheme) private var colorScheme
    @State private var isAppActive: Bool = NSApplication.shared.isActive
    @State private var isEditing: Bool
    @State private var editingName: String
    @State private var isDeletionActive = false
    @State private var fillProgress: CGFloat = 0
    @State private var deleteTimer: Timer?
    @State private var isCommandKeyPressed = false
    let autoEdit: Bool
    var isUnavailable: Bool = false
    let onRequestReset: (Profile) -> Void
    @State private var isHandleHover = false
    @State private var isHandleDragging = false

    init(profile: Profile,
         controller: ProfileListViewController,
         autoEdit: Bool,
         dragItem: Binding<Profile?>,
         dragOverId: Binding<UUID?>,
         isUnavailable: Bool = false,
         onRequestReset: @escaping (Profile) -> Void) {
        self.profile = profile
        self.controller = controller
        self.autoEdit = autoEdit
        self.isUnavailable = isUnavailable
        self.onRequestReset = onRequestReset
        _dragItem = dragItem
        _dragOverId = dragOverId
        _editingName = State(initialValue: profile.name)
        _isEditing = State(initialValue: autoEdit)
    }

    var body: some View {
        // Selectable when every saved monitor has at least an exact-name or resolution-only match among current screens
        let isSelectable = profile.monitors.map { matchStatus(for: $0) }.allSatisfy { $0 != .missing }
        let compatibility = isProfileOrientationCompatible(profile)
        HStack(alignment: .center, spacing: 12) {
            // Drag handle (burger icon) with proper macOS hand cursor behavior
            dragHandleView()

            // Dedicated preview column
            MiniProfileTilesView(profileId: profile.id)
                .frame(width: 90, height: 70)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.secondary.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.secondary.opacity(0.15), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    if isEditing {
                        EditableProfileNameView(text: $editingName) { submitProfileName() }
                            .frame(height: 22)
                            .onAppear { focusSoon() }
                    } else {
                        Text(profile.name)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(isUnavailable ? .secondary : (isSelectable && compatibility.compatible ? .primary : .secondary))
                            .onTapGesture(count: 2) { beginEditing() }
                            .onTapGesture { if isSelectable && compatibility.compatible && !isUnavailable { controller.setActiveProfile(profile) } }
                            .help(compatibility.compatible ? "" : (compatibility.reason ?? "🟢Disabled due to different display alignment"))
                    }

                    Spacer(minLength: 8)

                    HStack(spacing: 8) {
                        if !isUnavailable {
                            Button(action: openProfileEditor) { Image(systemName: "slider.horizontal.3") }
                                .buttonStyle(.plain)
                                .help("🟢Open Profile Editor")
                                .frame(height: 24)
                        }
                        Button(action: { onRequestReset(profile) }) {
                            Image(systemName: "arrow.counterclockwise.circle")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("🟢Reset this profile to match current monitors")
                        .frame(height: 24)
                        .opacity(isUnavailable ? 0.85 : 1)
                        .accessibilityLabel("🟢Reset Profile")
                        deleteButton
                            .frame(height: 24)
                    }
                }

                // Monitor list with clearer separation
                if !profile.monitors.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(profile.monitors.enumerated()), id: \.element.device) { index, monitor in
                            let status = matchStatus(for: monitor)
                            HStack(spacing: 6) {
                                Text("🟢Monitor \(index + 1):")
                                    .fontWeight(.medium)
                                Text(monitor.device)
                                Text(resolutionText(for: monitor))
                                    .foregroundColor(.secondary)
                                Circle()
                                    .fill(color(for: status))
                                    .frame(width: 6, height: 6)
                                    .help(statusHelpText(status: status, monitor: monitor))
                            }
                            .font(.system(size: 10))
                            .foregroundColor(.secondary.opacity(isUnavailable ? 0.9 : 1))
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .padding(.vertical, 12) // increased general padding between profiles
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: .windowBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(profile.isActive ? (isAppActive ? ColorStore.shared.accentColor : Color.secondary.opacity(0.6)) : Color.gray.opacity(0.2), lineWidth: profile.isActive ? 1.2 : 1)
                )
        )
    .opacity(dragItem?.id == profile.id ? 0.35 : (isUnavailable ? 1 : ((isSelectable && compatibility.compatible) ? 1 : 0.45)))
        .scaleEffect(dragItem?.id == profile.id ? 0.97 : 1)
        .animation(.spring(response: 0.28, dampingFraction: 0.83), value: dragItem?.id == profile.id)
    .onTapGesture { if isSelectable && compatibility.compatible && !isUnavailable { controller.setActiveProfile(profile) } }
        .onAppear {
            addFlagMonitor()
            if autoEdit { isEditing = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isAppActive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            isAppActive = false
        }
        .onReceive(controller.$shouldFinalizeEdits) { finalize in
            if finalize && isEditing { submitProfileName() }
        }
        .onDisappear {
            if dragOverId == profile.id { dragOverId = nil }
            resetCursor()
        }
    }

    // Conditionally attach onDrag without complex chained generics to help the compiler
    @ViewBuilder
    private func dragHandleView() -> some View {
        let base = Image(systemName: "line.3.horizontal")
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(.secondary)
            .frame(width: 24, height: 24)
            .padding(.leading, 2)
            .contentShape(Rectangle())
            .help(isUnavailable ? "🟢Reordering disabled for unavailable profile" : "🟢Drag to reorder profiles")
            .onHover { inside in
                isHandleHover = inside
                updateCursor()
            }

        if isUnavailable {
            base
                .onDisappear { resetCursor() }
        } else {
            base
                .onDrag {
                    dragItem = profile
                    isHandleDragging = true
                    updateCursor()
                    return NSItemProvider(object: profile.name as NSString)
                }
                .onChange(of: dragItem?.id) { _, newValue in
                    if (newValue != profile.id || newValue == nil) && isHandleDragging {
                        isHandleDragging = false
                        updateCursor()
                    }
                }
                .onDisappear { resetCursor() }
        }
    }

    private var deleteButton: some View {
        ZStack {
            if isDeletionActive {
                Circle()
                    .stroke(Theme.textColor(for: colorScheme), lineWidth: 1.3)
                    .frame(width: 16, height: 16)
                Circle()
                    .trim(from: 0, to: fillProgress)
                    .stroke(Color.red, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .frame(width: 16, height: 16)
                    .rotationEffect(.degrees(-90))
            } else {
                Image(systemName: "trash")
                    .foregroundColor(isCommandKeyPressed ? .red : .secondary)
            }
        }
        .frame(width: 18, height: 18)
        .contentShape(Rectangle())
        // Instant delete with Command key
        .onTapGesture { if isCommandKeyPressed { commitDeletion() } }
        // Press-and-hold progress (mouse down starts, mouse up cancels)
        .onLongPressGesture(minimumDuration: 30, maximumDistance: 100, pressing: { pressing in
            if pressing {
                if !isCommandKeyPressed && !isDeletionActive {
                    isDeletionActive = true
                    startDeletionTimer()
                }
            } else {
                // Mouse released before completion
                if isDeletionActive { cancelDeletion() }
            }
        }, perform: {})
        .help(isCommandKeyPressed ? "🟢Delete instantly" : "🟢Hold mouse button to delete (or hold ⌘ and click)")
    }

    // MARK: - Actions
    private func openProfileEditor() {
        ProfileEditorViewController.shared.showWindow(with: profile)
    }

    private func beginEditing() { if !isEditing { isEditing = true } }
    private func submitProfileName() {
        var updated = profile
        updated.name = editingName
        controller.updateProfile(updated)
        isEditing = false
    }

    private func startDeletionTimer() {
        fillProgress = 0
        deleteTimer?.invalidate()
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { timer in
            fillProgress += 0.02 // fills in ~1 second
            if fillProgress >= 1.0 {
                timer.invalidate()
                commitDeletion()
            }
        }
    }
    private func cancelDeletion() {
        deleteTimer?.invalidate(); deleteTimer = nil; isDeletionActive = false; fillProgress = 0
    }
    private func commitDeletion() {
        cancelDeletion()
        controller.deleteProfile(profile)
    }

    // MARK: - Monitor matching helpers
    private enum MatchStatus { case exact, resolutionOnly, missing }

    private func matchStatus(for monitor: Monitor) -> MatchStatus {
        let screens = NSScreen.screens
        // Exact name match
        if screens.contains(where: { $0.localizedName == monitor.device }) {
            return .exact
        }
        // Resolution-only match within tiny epsilon
        let epsilon: CGFloat = 0.5
        if screens.contains(where: { scr in
            let f = scr.frame
            return abs(f.width - monitor.totalWidth) < epsilon && abs(f.height - monitor.totalHeight) < epsilon
        }) { return .resolutionOnly }
        return .missing
    }

    private func resolutionText(for monitor: Monitor) -> String {
        "( \(Int(monitor.totalWidth)) x \(Int(monitor.totalHeight)) )"
    }

    private func statusHelpText(status: MatchStatus, monitor: Monitor) -> String {
        switch status {
        case .exact:
            return "Connected: matches ‘\(monitor.device)’"
        case .resolutionOnly:
            return "Connected: same resolution (name differs)"
        case .missing:
            return "Not connected: no display matches by name or resolution"
        }
    }

    private func color(for status: MatchStatus) -> Color {
        switch status {
        case .exact: return .green
        case .resolutionOnly: return .yellow
        case .missing: return .red
        }
    }

    private func addFlagMonitor() {
        NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            isCommandKeyPressed = event.modifierFlags.contains(.command)
            return event
        }
    }

    private func focusSoon() {
        // Defer focus attempts until the window hierarchy is stable to avoid
        // transient ViewBridge (Code=18) cancellation warnings that can occur
        // when activating too early during layout/scroll animations.
        attemptDeferredFocus(triesRemaining: 6)
    }

    private func attemptDeferredFocus(triesRemaining: Int) {
        guard triesRemaining > 0 else { return }
        // ~1 frame delay (60fps) between attempts
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) {
            // Proceed only when a key window exists and we are still in editing mode.
            // (EditableProfileNameView is expected to claim first responder itself;
            // we only needed to wait for a stable window.)
            if NSApp.keyWindow != nil && isEditing {
                // Nothing explicit needed; avoiding NSApp.activate prevents churn in
                // the responder chain that led to benign ViewBridge warnings.
                return
            }
            // Try again (window not ready yet or editing toggled off mid-way)
            attemptDeferredFocus(triesRemaining: triesRemaining - 1)
        }
    }

    // MARK: - Cursor Handling
    private func updateCursor() {
        // Use open hand on hover, closed hand while dragging, arrow otherwise.
        if isHandleDragging {
            NSCursor.closedHand.set()
        } else if isHandleHover {
            NSCursor.openHand.set()
        } else {
            NSCursor.arrow.set()
        }
    }

    private func resetCursor() {
        isHandleHover = false
        isHandleDragging = false
        NSCursor.arrow.set()
    }
}

// MARK: - Unavailable Section Header with description and toggle
private struct UnavailableSectionHeader: View {
    @Binding var showUnavailable: Bool
    @Environment(\.colorScheme) private var colorScheme
    @State private var availableWidth: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            // Title same font size as toggle and primary color
            Text("🟢Unavailable Profiles")
                .font(.system(size: 12, weight: .semibold))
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
                    Text("🟢Profiles may be unavailable if their saved monitor arrangement doesn't precisely match your current displays, or if some saved monitors are missing or renamed.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: max(0, availableWidth * 0.8), alignment: .leading)

                    Spacer(minLength: 8)

                    Button(action: { showUnavailable.toggle() }) {
                        HStack(spacing: 4) {
                            Image(systemName: showUnavailable ? "chevron.up" : "chevron.down")
                            Text(showUnavailable ? "🟢Hide" : "🟢Show")
                        }
                        .font(.system(size: 12, weight: .medium))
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
        .padding(.horizontal, 4)
    }
}

// Uses shared AvailableWidthKey from Utils/PreferenceKeys.swift

private struct ProfileDragPlaceholder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .strokeBorder(ColorStore.shared.accentColor.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(ColorStore.shared.accentColor.opacity(0.12))
            )
            .frame(height: 78)
            .padding(.horizontal, 10)
            .accessibilityHidden(true)
    }
}

// MARK: - Reorder Drop Delegate
private struct ProfileReorderDropDelegate: DropDelegate {
    let target: Profile
    let profiles: [Profile]
    let controller: ProfileListViewController
    @Binding var dragItem: Profile?
    @Binding var dragOverId: UUID?

    func dropEntered(info: DropInfo) {
        guard let dragging = dragItem, dragging.id != target.id else { return }
        // Only update highlight; actual reordering happens on performDrop to avoid jitter.
        dragOverId = target.id
    }

    func performDrop(info: DropInfo) -> Bool {
        defer { dragItem = nil; dragOverId = nil }
        guard let dragging = dragItem, dragging.id != target.id else { return true }
        // Use latest ordered list from controller to compute accurate indices
        let ordered = controller.profiles.sorted { $0.order < $1.order }
        guard let fromIndex = ordered.firstIndex(where: { $0.id == dragging.id }),
              let toIndex = ordered.firstIndex(where: { $0.id == target.id }) else { return true }
        controller.moveProfile(fromOffsets: IndexSet(integer: fromIndex), toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex)
        return true
    }
    func dropExited(info: DropInfo) { if dragOverId == target.id { dragOverId = nil } }
    func validateDrop(info: DropInfo) -> Bool { true }
}
