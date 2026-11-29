// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

struct ProfilesView: View {
    @ObservedObject var controller: ProfileListViewController
    @ObservedObject private var profileStore = ProfileStore.shared
    @ObservedObject private var globalStore = GlobalStore.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var keyMonitorToken: UUID?
    // Deferred add profile state
    @State private var isAddInProgress = false
    @State private var addFillProgress: CGFloat = 0
    @State private var addTimer: Timer?
    // Unavailable section collapse toggle
    @State private var showUnavailable: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            content
            Spacer(minLength: 0)
            // Bottom hint
            Text(LocalizationService.shared.string("profiles.rename_hint"))
                .font(.footnote)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)
        }
        .padding(16)
        .contentShape(Rectangle())
        .onTapGesture {
            // Finalize any active profile name edits when clicking in the view background
            controller.finalizeEdits()
        }
        .instantTooltipHost()
        .transaction { tx in
            if globalStore.animationsDisabled { tx.disablesAnimations = true }
        }
        .onAppear { registerTabMonitor() }
        .onDisappear { unregisterTabMonitor() }
    }

    private var header: some View {
        HStack {
            Text(LocalizationService.shared.string("profiles.title"))
                .font(.headline).bold()
            Spacer()
            Button(action: { AutoMappingFlowController.shared.begin() }) {
                HStack(spacing: 6) {
                    Image(systemName: "plus.square.on.square")
                    Text(LocalizationService.shared.string("profiles.add_auto"))
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(LocalizationService.shared.string("profiles.add_auto"))
            }
            .keyboardShortcut(.init("n"), modifiers: [.command, .option])
            .help(LocalizationService.shared.string("profiles.add_auto_help"))
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.gray.opacity(0.15))
            .cornerRadius(6)
            .foregroundColor(.primary)
            Button(action: beginDeferredAddProfile) {
                HStack(spacing: 6) {
                    // Swap the plus icon for a progress ring while adding; keeps button width stable.
                    if isAddInProgress {
                        RingProgressView(progress: addFillProgress)
                    } else {
                        Image(systemName: "plus")
                    }
                    Text(LocalizationService.shared.string("profiles.add"))
                        .opacity(isAddInProgress ? 0.55 : 1)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(LocalizationService.shared.string("profiles.add"))
            }
            .disabled(isAddInProgress)
            .keyboardShortcut(.init("n"), modifiers: [.command])
            .help(LocalizationService.shared.string("profiles.add_help"))
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.gray.opacity(0.15))
            .cornerRadius(6)
            .foregroundColor(.primary)
            .overlay(
                Group {
                    if profileStore.profiles.isEmpty && !globalStore.suppressOnboarding {
                        ZStack {
                            if globalStore.animationsDisabled {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(ColorStore.shared.accentColor.opacity(0.7), lineWidth: 2)
                                    .shadow(color: ColorStore.shared.accentColor.opacity(0.55), radius: 16)
                                    .shadow(color: ColorStore.shared.accentColor.opacity(0.30), radius: 28)
                            } else {
                                MagicGlow(cornerRadius: 8, color: ColorStore.shared.accentColor)
                                RunningBorderGlow(cornerRadius: 8, color: ColorStore.shared.accentColor)
                            }
                        }
                        .padding(-4)
                        .allowsHitTesting(false)
                        .transition(globalStore.animationsDisabled ? .identity : .opacity)
                    }
                }
            )
        }
        .padding(.horizontal, 4)
    }

    private var content: some View {
        Group {
            if profileStore.profiles.isEmpty {
                VStack(spacing: 8) {
                    Text(LocalizationService.shared.string("profiles.empty_title"))
                        .font(.headline)
                    Text(LocalizationService.shared.string("profiles.empty_message"))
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
                            let availableIndices: [Int] = available.compactMap { p in ordered.firstIndex(where: { $0.id == p.id }) }

                            // Available Profiles
                            ForEach(Array(available.enumerated()), id: \.element.id) { index, profile in
                                ProfileManagerRow(
                                    profile: profile,
                                    controller: controller,
                                    autoEdit: profile.id == controller.newProfileId,
                                    canMoveUp: index > 0,
                                    canMoveDown: index < available.count - 1,
                                    onMoveUp: { moveProfileWithinSection(profile: profile, ordered: ordered, sectionIndices: availableIndices, sectionIndex: index, direction: -1) },
                                    onMoveDown: { moveProfileWithinSection(profile: profile, ordered: ordered, sectionIndices: availableIndices, sectionIndex: index, direction: 1) },
                                    onRequestDuplicate: { duplicateProfile($0) }
                                )
                                .id(profile.id)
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
                                    let unavailableIndices: [Int] = unavailable.compactMap { p in ordered.firstIndex(where: { $0.id == p.id }) }
                                    VStack(spacing: 10) {
                                        ForEach(Array(unavailable.enumerated()), id: \.element.id) { index, profile in
                                            ProfileManagerRow(
                                                profile: profile,
                                                controller: controller,
                                                autoEdit: false,
                                                canMoveUp: index > 0,
                                                canMoveDown: index < unavailable.count - 1,
                                                onMoveUp: { moveProfileWithinSection(profile: profile, ordered: ordered, sectionIndices: unavailableIndices, sectionIndex: index, direction: -1) },
                                                onMoveDown: { moveProfileWithinSection(profile: profile, ordered: ordered, sectionIndices: unavailableIndices, sectionIndex: index, direction: 1) },
                                                isUnavailable: true,
                                                onRequestDuplicate: { duplicateProfile($0) }
                                            )
                                            .id(profile.id)
                                        }
                                    }
                                    .padding(.top, 12) // extra space from description to first disabled profile
                                }
                            }
                        }
                        .padding(.vertical, 4)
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

    private func duplicateProfile(_ profile: Profile) {
        controller.duplicateProfile(profile)
    }

    @MainActor
    private func moveProfileWithinSection(profile: Profile, ordered: [Profile], sectionIndices: [Int], sectionIndex: Int, direction: Int) {
        let newSectionIndex = sectionIndex + direction
        guard newSectionIndex >= 0, newSectionIndex < sectionIndices.count else { return }

        guard let currentGlobalIndex = ordered.firstIndex(where: { $0.id == profile.id }) else { return }
        let targetGlobalIndex = sectionIndices[newSectionIndex]

        // Calculate the correct insertion offset:
        // When moving DOWN (to a higher index), we insert at targetGlobalIndex + 1
        // When moving UP (to a lower index), we insert at targetGlobalIndex
        // BUT: after removal from currentGlobalIndex, if targetGlobalIndex > currentGlobalIndex,
        // all indices after currentGlobalIndex shift down by 1, so we don't add 1 in that case.
        let toOffset: Int
        if direction > 0 {
            // Moving down: insert after the target position
            toOffset = targetGlobalIndex + 1
        } else {
            // Moving up: insert at the target position
            toOffset = targetGlobalIndex
        }

        controller.moveProfile(fromOffsets: IndexSet(integer: currentGlobalIndex), toOffset: toOffset)
        performMoveFeedback()
    }

    @MainActor
    private func performMoveFeedback() {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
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

    // MARK: - Key Handling
    private func registerTabMonitor() {
        if keyMonitorToken != nil { return }
        keyMonitorToken = LocalKeyEventCenter.shared.addHandler { [weak controller] event in
            guard let controller else { return false }
            guard event.type == .keyDown, event.keyCode == 48 else { return false }
            let disallowed: NSEvent.ModifierFlags = [.command, .option, .control]
            if event.modifierFlags.intersection(disallowed).isEmpty {
                controller.activateNextProfile()
                return true
            }
            return false
        }
    }

    private func unregisterTabMonitor() {
        if let token = keyMonitorToken {
            LocalKeyEventCenter.shared.removeHandler(token)
            keyMonitorToken = nil
        }
    }
}

// MARK: - Shared Progress Ring View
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

private struct ProfileManagerRow: View {
    let profile: Profile
    @ObservedObject var controller: ProfileListViewController
    @ObservedObject private var globalStore = GlobalStore.shared
    @ObservedObject private var commandTracker = CommandKeyTracker.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var isEditing: Bool
    @State private var editingName: String
    @State private var originalName: String
    @State private var hasRegisteredAutoEditSession = false
    @State private var isDeletionActive = false
    @State private var fillProgress: CGFloat = 0
    @State private var deleteTimer: Timer?
    @State private var isCommandKeyPressed = CommandKeyTracker.shared.isCommandPressed
    @State private var isDuplicateInProgress = false
    @State private var duplicateFillProgress: CGFloat = 0
    @State private var duplicateTimer: Timer?
    @State private var isEditorIconHovered = false
    @State private var isOptionsIconHovered = false
    @State private var isDeleteIconHovered = false
    @State private var isMoveUpHovered = false
    @State private var isMoveDownHovered = false
    let autoEdit: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    var isUnavailable: Bool = false
    let onRequestDuplicate: (Profile) -> Void

    private var usesGlobalUtilityKey: Bool { profile.utilityKeyOverride == nil }
    private var usesGlobalAccentColor: Bool { profile.accentColorOverride == nil }
    private var effectiveUtilityKey: UtilityKey { profile.utilityKeyOverride ?? globalStore.settings.utilityKey }
    private var currentDeactivationKey: UtilityKey? { globalStore.settings.deactivationKey }
    private var isAlwaysActiveModeConfigured: Bool { effectiveUtilityKey.isAlwaysActive }
    private var accentPreviewColor: Color {
        let preference = profile.accentColorOverride ?? globalStore.settings.accentColorPreference
        if preference == .system {
            return Color(NSColor.controlAccentColor)
        }
        return preference.color
    }
    private var deactivationMenuForegroundColor: Color {
        isAlwaysActiveModeConfigured ? .secondary : Color.secondary.opacity(0.35)
    }
    private var utilityMenuHelpText: String {
        if usesGlobalUtilityKey {
            return LocalizationService.shared.string("profiles.utility_global", globalStore.settings.utilityKey.displayName)
        }
        return LocalizationService.shared.string("profiles.utility_override", effectiveUtilityKey.displayName)
    }
    private var deactivationMenuHelpText: String {
        if !isAlwaysActiveModeConfigured {
            return LocalizationService.shared.string("profiles.deactivation_inactive")
        }
        if let key = currentDeactivationKey {
            return LocalizationService.shared.string("profiles.deactivation_key", key.displayName)
        }
        return LocalizationService.shared.string("profiles.deactivation_choose")
    }
    private var accentMenuHelpText: String {
        if usesGlobalAccentColor {
            let globalName = globalStore.settings.accentColorPreference.description
            return LocalizationService.shared.string("profiles.accent_global", globalName)
        }
        if let override = profile.accentColorOverride {
            return LocalizationService.shared.string("profiles.accent_override", override.description)
        }
        return LocalizationService.shared.string("profiles.accent_global_fallback")
    }
    private var deleteTooltipText: String {
        isCommandKeyPressed ? LocalizationService.shared.string("profiles.delete_instant") : LocalizationService.shared.string("profiles.delete_hold")
    }

    init(profile: Profile,
         controller: ProfileListViewController,
         autoEdit: Bool,
         canMoveUp: Bool,
         canMoveDown: Bool,
         onMoveUp: @escaping () -> Void,
         onMoveDown: @escaping () -> Void,
         isUnavailable: Bool = false,
         onRequestDuplicate: @escaping (Profile) -> Void) {
        self.profile = profile
        self.controller = controller
        self.autoEdit = autoEdit
        self.canMoveUp = canMoveUp
        self.canMoveDown = canMoveDown
        self.onMoveUp = onMoveUp
        self.onMoveDown = onMoveDown
        self.isUnavailable = isUnavailable
        self.onRequestDuplicate = onRequestDuplicate
        _editingName = State(initialValue: profile.name)
        _originalName = State(initialValue: profile.name)
        _isEditing = State(initialValue: autoEdit)
    }

    var body: some View {
        let isSelectable = profile.monitors.map { matchStatus(for: $0) }.allSatisfy { $0 != .missing }
        let compatibility = isProfileOrientationCompatible(profile)
        GroupBox {
            HStack(alignment: .center, spacing: 12) {
                // Left: compact, non-interactive mini preview of the profile's tiles
                ZStack {
                    RoundedRectangle(cornerRadius: Theme.Sizes.cornerRadius)
                        .fill(Color.secondary.opacity(colorScheme == .dark ? 0.18 : 0.08))
                    MiniProfileTilesView(profileId: profile.id, highlight: profile.isActive)
                        .padding(6)
                }
                .frame(width: 96)
                .frame(maxHeight: .infinity)
                .accessibilityHidden(true)

                // Right: existing content, unchanged—just shifted right next to the preview
                VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                if isEditing {
                    ZStack(alignment: .leading) {
                        EditableProfileNameView(
                            text: $editingName,
                            onSubmit: { submitProfileName() },
                            onCancel: { cancelProfileNameEdit() }
                        )
                            .onAppear { focusSoon() }
                            // Size to fit content (text + hint), but don't shrink below a baseline width
                            .fixedSize(horizontal: true, vertical: false)

                        // Glow around the name while in edit mode (covers the whole content width)
                        // Suppress this glow when onboarding is suppressed.
                        if !globalStore.suppressOnboarding {
                            ZStack {
                                if GlobalStore.shared.animationsDisabled {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(ColorStore.shared.accentColor.opacity(0.7), lineWidth: 2)
                                        .shadow(color: ColorStore.shared.accentColor.opacity(0.55), radius: 12)
                                        .shadow(color: ColorStore.shared.accentColor.opacity(0.30), radius: 20)
                                } else {
                                    MagicGlow(cornerRadius: 6, color: ColorStore.shared.accentColor)
                                    RunningBorderGlow(cornerRadius: 6, color: ColorStore.shared.accentColor)
                                }
                            }
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                            .transition(GlobalStore.shared.animationsDisabled ? .identity : .opacity)
                        }
                    }
                    .frame(height: 22, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 180, alignment: .leading)
                } else {
                    Text(profile.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(
                            (isUnavailable || !(isSelectable && compatibility.compatible))
                            ? .secondary
                            : (profile.isActive ? ColorStore.shared.accentColor : .primary)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { beginEditing() }
                        .onTapGesture {
                            // Finalize any active edits before selecting
                            controller.finalizeEdits()
                            if isSelectable && compatibility.compatible && !isUnavailable {
                                controller.setActiveProfile(profile)
                            }
                        }
                        .help(compatibility.compatible ? "" : (compatibility.reason ?? LocalizationService.shared.string("profiles.disabled_alignment")))
                        .iBeamOnHover()
                }

                Spacer(minLength: 8)

                activeStatusBadge
                    .opacity(profile.isActive ? 1 : 0)
                    .allowsHitTesting(profile.isActive)
                    .accessibilityHidden(!profile.isActive)
            }

            Divider()

            HStack(alignment: .center, spacing: 12) {
                VStack(spacing: 3) {
                    moveButton(systemName: "chevron.up", isEnabled: canMoveUp, action: onMoveUp, accessibilityLabel: LocalizationService.shared.string("profiles.move_up"))
                    moveButton(systemName: "chevron.down", isEnabled: canMoveDown, action: onMoveDown, accessibilityLabel: LocalizationService.shared.string("profiles.move_down"))
                }
                .frame(maxHeight: .infinity, alignment: .center)

                VStack(alignment: .leading, spacing: 4) {
                    if !profile.monitors.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(profile.monitors.enumerated()), id: \.element.device) { _, monitor in
                                let status = matchStatus(for: monitor)
                                HStack(spacing: 8) {
                                    Image(systemName: "display")
                                        .font(.system(size: 11, weight: .regular))
                                        .foregroundColor(color(for: status).opacity(isUnavailable ? 0.85 : 1))
                                        .help(statusHelpText(status: status, monitor: monitor))
                                        .accessibilityLabel(Text(statusAccessibilityLabel(status: status, monitor: monitor)))

                                    Text(monitor.device)
                                        .font(.system(size: 11))
                                        .foregroundColor(Theme.textColor(for: colorScheme).opacity(isUnavailable ? 0.9 : 1))

                                    Text("·")
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary.opacity(isUnavailable ? 0.9 : 1))

                                    Text("\(Int(monitor.totalWidth)) × \(Int(monitor.totalHeight))")
                                        .font(.system(size: 11))
                                        .monospacedDigit()
                                        .foregroundColor(.secondary.opacity(isUnavailable ? 0.9 : 1))
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)

                Spacer(minLength: 8)

                let hitSlop: CGFloat = 2
                HStack(spacing: 8) {
                    if !isUnavailable {
                        ZStack(alignment: .center) {
                            // Invisible, larger hit target
                            Rectangle()
                                .fill(Color.clear)
                                .frame(width: 24 + hitSlop * 2, height: 24 + hitSlop * 2)
                                .contentShape(Rectangle())
                                .onTapGesture { openProfileEditor() }

                            // Visible icon centered on top
                            Image(systemName: "square.and.pencil")
                                .font(.system(size: 14))
                                .fontWeight(.medium)
                                .foregroundColor(isEditorIconHovered ? (colorScheme == .dark ? .white : .primary) : .secondary)
                                .frame(width: 24, height: 24)
                                .allowsHitTesting(false)
                        }
                        .frame(width: 24 + hitSlop * 2, height: 24 + hitSlop * 2)
                        .onHover { hovering in isEditorIconHovered = hovering }
                        .instantTooltip(LocalizationService.shared.string("profiles.open_editor"))
                        .accessibilityLabel(Text("Open Profile Editor"))
                        .accessibilityAddTraits(.isButton)
                        .background(
                            Group {
                                // Overlay glow when the controller requests a hint for this profile
                                if controller.highlightEditorIconProfileId == profile.id {
                                    if !globalStore.suppressOnboarding {
                                        ZStack {
                                            if GlobalStore.shared.animationsDisabled {
                                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                    .stroke(ColorStore.shared.accentColor.opacity(0.7), lineWidth: 2)
                                                    .shadow(color: ColorStore.shared.accentColor.opacity(0.55), radius: 10)
                                                    .shadow(color: ColorStore.shared.accentColor.opacity(0.30), radius: 18)
                                            } else {
                                                MagicGlow(cornerRadius: 6, color: ColorStore.shared.accentColor)
                                                RunningBorderGlow(cornerRadius: 6, color: ColorStore.shared.accentColor)
                                            }
                                        }
                                        .frame(width: 24 + hitSlop * 2, height: 24 + hitSlop * 2)
                                        .transition(GlobalStore.shared.animationsDisabled ? .identity : .opacity)
                                        .allowsHitTesting(false)
                                        .accessibilityHidden(true)
                                    }
                                }
                            }
                        )
                    }
                    profileOptionsMenu
                        .padding(hitSlop)
                        .instantTooltip(LocalizationService.shared.string("profiles.options"))
                        .contentShape(Rectangle())
                        .padding(-hitSlop)
                    deleteButton
                        .padding(hitSlop)
                        .onHover { hovering in isDeleteIconHovered = hovering }
                        .instantTooltip(deleteTooltipText)
                        .contentShape(Rectangle())
                        .padding(-hitSlop)
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(4)
        } label: { EmptyView() }
        .opacity(isUnavailable ? 1 : ((isSelectable && compatibility.compatible) ? 1 : 0.45))
        .onTapGesture {
            // Finalize any active edits before selecting
            if isEditing {
                submitProfileName()
            } else if isSelectable && compatibility.compatible && !isUnavailable {
                controller.setActiveProfile(profile)
            }
        }
        .onAppear {
            commandTracker.refreshFromCurrentFlags()
            isCommandKeyPressed = commandTracker.isCommandPressed
            if isEditing && !hasRegisteredAutoEditSession {
                hasRegisteredAutoEditSession = true
                controller.beginProfileNameEditing()
            }
        }
        .onReceive(controller.$shouldFinalizeEdits) { finalize in
            if finalize && isEditing { submitProfileName() }
        }
        .onReceive(commandTracker.$isCommandPressed) { newValue in
            if isCommandKeyPressed != newValue {
                isCommandKeyPressed = newValue
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .duplicateProfile)) { notification in
            if let profileId = notification.userInfo?["profileId"] as? UUID, profileId == profile.id {
                beginDeferredDuplicate()
            }
        }
        .onChange(of: profile.name) { _, newValue in
            if !isEditing {
                editingName = newValue
                originalName = newValue
            }
        }
        .onChange(of: isEditing) { _, editing in
            if editing {
                hasRegisteredAutoEditSession = true
                controller.beginProfileNameEditing()
            } else {
                controller.endProfileNameEditing()
                hasRegisteredAutoEditSession = false
            }
        }
        .onDisappear {
            if isEditing {
                controller.endProfileNameEditing()
                hasRegisteredAutoEditSession = false
            }
            cancelDeletion()
        }
    }

    @ViewBuilder
    private func moveButton(systemName: String, isEnabled: Bool, action: @escaping () -> Void, accessibilityLabel: String) -> some View {
        let tooltip = isEnabled ? accessibilityLabel : LocalizationService.shared.string("profiles.reorder_unavailable")
        let isUp = systemName.contains("up")
        let isHovered = isUp ? isMoveUpHovered : isMoveDownHovered

        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .regular))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .foregroundColor(
            isEnabled ?
                (isHovered ? (colorScheme == .dark ? .white : .primary) : .secondary)
                : Color.secondary.opacity(0.4)
        )
        .onHover { hovering in
            if isUp {
                isMoveUpHovered = hovering
            } else {
                isMoveDownHovered = hovering
            }
        }
        .instantTooltip(tooltip)
        .accessibilityLabel(Text(tooltip))
    }

    private var profileOptionsMenu: some View {
        Button(action: {
            showNativeContextMenu()
        }) {
            Image(systemName: "gearshape")
                .symbolRenderingMode(.monochrome)
                .font(.system(size: 14))
                .fontWeight(.medium)
                .foregroundColor(isOptionsIconHovered ? (colorScheme == .dark ? .white : .primary) : .secondary)
        }
        .buttonStyle(.plain)
        .tint(isOptionsIconHovered ? (colorScheme == .dark ? .white : .primary) : .secondary)
        .frame(width: 24, height: 24)
        .contentShape(Rectangle())
        .onHover { hovering in isOptionsIconHovered = hovering }
        .opacity(isUnavailable ? 0.85 : 1)
        .accessibilityLabel(Text("Profile options menu"))
    }

    private func showNativeContextMenu() {
        let menu = NSMenu()

        // Utility Key submenu
        let utilityKeyMenu = NSMenu()
        let utilityGlobalItem = NSMenuItem(title: LocalizationService.shared.string("profiles.use_global"), action: #selector(ProfileRowCoordinator.selectUtilityKeyOverride(_:)), keyEquivalent: "")
        utilityGlobalItem.target = ProfileRowCoordinator.shared
        utilityGlobalItem.representedObject = ProfileRowCoordinator.UtilityKeySelection(profileId: profile.id, key: nil)
        utilityGlobalItem.state = usesGlobalUtilityKey ? .on : .off
        utilityKeyMenu.addItem(utilityGlobalItem)
        utilityKeyMenu.addItem(.separator())

        for (index, key) in UtilityKey.allCases.enumerated() {
            let item = NSMenuItem(title: key.displayName, action: #selector(ProfileRowCoordinator.selectUtilityKeyOverride(_:)), keyEquivalent: "")
            item.target = ProfileRowCoordinator.shared
            item.representedObject = ProfileRowCoordinator.UtilityKeySelection(profileId: profile.id, key: key)
            item.state = profile.utilityKeyOverride == key ? .on : .off
            utilityKeyMenu.addItem(item)
            if index == 0 {
                utilityKeyMenu.addItem(.separator())
            }
        }

        let utilityKeyMenuItem = NSMenuItem(title: LocalizationService.shared.string("profiles.utility_key"), action: nil, keyEquivalent: "")
        utilityKeyMenuItem.submenu = utilityKeyMenu
        menu.addItem(utilityKeyMenuItem)

        // Deactivation Key submenu
        if isAlwaysActiveModeConfigured {
            let deactivationKeyMenu = NSMenu()
            let noDeactivationItem = NSMenuItem(title: LocalizationService.shared.string("profiles.no_deactivation"), action: #selector(ProfileRowCoordinator.selectDeactivationKey(_:)), keyEquivalent: "")
            noDeactivationItem.target = ProfileRowCoordinator.shared
            noDeactivationItem.representedObject = ProfileRowCoordinator.DeactivationKeySelection(key: nil)
            noDeactivationItem.state = currentDeactivationKey == nil ? .on : .off
            deactivationKeyMenu.addItem(noDeactivationItem)
            deactivationKeyMenu.addItem(.separator())

            for key in UtilityKey.deactivationCandidates {
                let item = NSMenuItem(title: key.displayName, action: #selector(ProfileRowCoordinator.selectDeactivationKey(_:)), keyEquivalent: "")
                item.target = ProfileRowCoordinator.shared
                item.representedObject = ProfileRowCoordinator.DeactivationKeySelection(key: key)
                item.state = currentDeactivationKey == key ? .on : .off
                deactivationKeyMenu.addItem(item)
            }

            let deactivationKeyMenuItem = NSMenuItem(title: LocalizationService.shared.string("profiles.deactivation_key_menu"), action: nil, keyEquivalent: "")
            deactivationKeyMenuItem.submenu = deactivationKeyMenu
            menu.addItem(deactivationKeyMenuItem)
        } else {
            let disabledItem = NSMenuItem(title: LocalizationService.shared.string("profiles.deactivation_key_menu"), action: nil, keyEquivalent: "")
            disabledItem.isEnabled = false
            menu.addItem(disabledItem)
        }

        // Accent Color submenu
        let accentColorMenu = NSMenu()
        let accentGlobalItem = NSMenuItem(title: LocalizationService.shared.string("profiles.use_global"), action: #selector(ProfileRowCoordinator.selectAccentColorOverride(_:)), keyEquivalent: "")
        accentGlobalItem.target = ProfileRowCoordinator.shared
        accentGlobalItem.representedObject = ProfileRowCoordinator.AccentColorSelection(profileId: profile.id, preference: nil)
        accentGlobalItem.state = usesGlobalAccentColor ? .on : .off
        accentColorMenu.addItem(accentGlobalItem)
        accentColorMenu.addItem(.separator())

        for preference in AccentColorPreference.allCases {
            let item = NSMenuItem(title: preference.description, action: #selector(ProfileRowCoordinator.selectAccentColorOverride(_:)), keyEquivalent: "")
            item.target = ProfileRowCoordinator.shared
            item.representedObject = ProfileRowCoordinator.AccentColorSelection(profileId: profile.id, preference: preference)
            item.state = profile.accentColorOverride == preference ? .on : .off
            accentColorMenu.addItem(item)
        }

        let accentColorMenuItem = NSMenuItem(title: LocalizationService.shared.string("profiles.accent_color"), action: nil, keyEquivalent: "")
        accentColorMenuItem.submenu = accentColorMenu
        menu.addItem(accentColorMenuItem)

        menu.addItem(.separator())

        // Duplicate action
        let duplicateItem = NSMenuItem(title: LocalizationService.shared.string("profiles.duplicate"), action: #selector(ProfileRowCoordinator.duplicateProfile(_:)), keyEquivalent: "")
        duplicateItem.target = ProfileRowCoordinator.shared
        duplicateItem.representedObject = profile.id
        duplicateItem.isEnabled = !isDuplicateInProgress
        menu.addItem(duplicateItem)

        // Show menu at mouse location
        let mouseLocation = NSEvent.mouseLocation
        menu.popUp(positioning: nil, at: mouseLocation, in: nil)
    }

    @ViewBuilder
    private func selectionRow(_ title: String, isSelected: Bool) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12))
            Spacer()
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func updateUtilityKeyOverride(_ override: UtilityKey?) {
        guard profile.utilityKeyOverride != override else { return }
        var updated = profile
        updated.utilityKeyOverride = override
        controller.updateProfile(updated)
        if controller.activeProfileId == profile.id {
            globalStore.applyActiveProfileOverrides(updated)
        }
    }

    private func updateDeactivationKey(_ key: UtilityKey?) {
        globalStore.updateDeactivationKey(key)
    }

    private func updateAccentColorOverride(_ override: AccentColorPreference?) {
        guard profile.accentColorOverride != override else { return }
        var updated = profile
        updated.accentColorOverride = override
        controller.updateProfile(updated)
        if controller.activeProfileId == profile.id {
            globalStore.applyActiveProfileOverrides(updated)
        }
    }

    private var activeStatusBadge: some View {
        Text(LocalizationService.shared.string("profiles.active"))
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(
                Capsule()
                    .fill(Color(nsColor: .systemGreen))
            )
            .accessibilityLabel("Active profile")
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
                    .fontWeight(.medium)
                    .foregroundColor(
                        isCommandKeyPressed ? .red :
                        (isDeleteIconHovered ? (colorScheme == .dark ? .white : .primary) : .secondary)
                    )
            }
        }
        .frame(width: 24, height: 24)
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
        .accessibilityLabel(Text("Delete profile"))
        .accessibilityHint(Text(deleteTooltipText))
    }

    // MARK: - Actions
    private func openProfileEditor() {
        controller.clearEditorIconHint()
        ProfileEditorViewController.shared.showWindow(with: profile)
    }

    private func beginEditing() {
        if !isEditing {
            originalName = profile.name
            editingName = profile.name
            isEditing = true
        }
    }
    private func submitProfileName() {
        var updated = profile
        let sanitized = Profile.clampedName(editingName)
        editingName = sanitized
        updated.name = sanitized
        originalName = sanitized
        controller.updateProfile(updated)
        isEditing = false

        // Trigger pending activation notification now that name is confirmed
        // Delay slightly to ensure the profile store has updated
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak controller, id = profile.id] in
            controller?.confirmProfileActivation(for: id)
        }

        // If this is the first profile ever and we've just confirmed its name,
        // nudge the user toward the Profile Editor by highlighting its icon.
        if !globalStore.suppressOnboarding,
           controller.profiles.count == 1,
           let first = controller.profiles.first,
           first.id == updated.id {
            controller.showEditorIconHint(for: updated.id)
        }
    }

    private func cancelProfileNameEdit() {
        editingName = originalName
        isEditing = false

        // Trigger pending activation notification even on cancel
        // Delay slightly to ensure any updates have propagated
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak controller, id = profile.id] in
            controller?.confirmProfileActivation(for: id)
        }
    }

    // MARK: - Duplicate deferred logic
    private func beginDeferredDuplicate() {
        guard !isDuplicateInProgress else { return }
        isDuplicateInProgress = true
        duplicateFillProgress = 0
        duplicateTimer?.invalidate()
        // Fill over ~0.45s to match the add profile animation
        duplicateTimer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { timer in
            let increment: CGFloat = 0.02 / 0.45 // normalized per tick
            duplicateFillProgress += increment
            if duplicateFillProgress >= 1 {
                timer.invalidate()
                commitDeferredDuplicate()
            }
        }
    }

    private func commitDeferredDuplicate() {
        onRequestDuplicate(profile)
        // Small post-duplicate cooldown to prevent immediate re-trigger during layout
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            resetDeferredDuplicateState()
        }
    }

    private func resetDeferredDuplicateState() {
        duplicateTimer?.invalidate(); duplicateTimer = nil
        duplicateFillProgress = 0
        isDuplicateInProgress = false
    }

    private func startDeletionTimer() {
        fillProgress = 0
        deleteTimer?.invalidate()
        deleteTimer = Timer(timeInterval: 0.02, repeats: true) { [self] timer in
            DispatchQueue.main.async {
                fillProgress += 0.02 // fills in ~1 second
                if fillProgress >= 1.0 {
                    timer.invalidate()
                    commitDeletion()
                }
            }
        }
        RunLoop.main.add(deleteTimer!, forMode: .common)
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

    private func statusBaseText(status: MatchStatus, monitor: Monitor) -> String {
        switch status {
        case .exact:
            return LocalizationService.shared.string("profiles.monitor_connected_exact", monitor.device)
        case .resolutionOnly:
            return LocalizationService.shared.string("profiles.monitor_connected_resolution")
        case .missing:
            return LocalizationService.shared.string("profiles.monitor_missing")
        }
    }

    private func statusHelpText(status: MatchStatus, monitor: Monitor) -> String {
        statusBaseText(status: status, monitor: monitor)
    }

    private func statusAccessibilityLabel(status: MatchStatus, monitor: Monitor) -> String {
        "\(statusBaseText(status: status, monitor: monitor))"
    }

    private func color(for status: MatchStatus) -> Color {
        switch status {
        case .exact: return .green
        case .resolutionOnly: return .orange
        case .missing: return .red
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
}

// MARK: - Unavailable Section Header with description and toggle
private struct UnavailableSectionHeader: View {
    @Binding var showUnavailable: Bool
    @Environment(\.colorScheme) private var colorScheme
    @State private var availableWidth: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            // Title same font size as toggle and primary color
            Text(LocalizationService.shared.string("profiles.unavailable_title"))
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
                    Text(LocalizationService.shared.string("profiles.unavailable_explanation"))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: max(0, availableWidth * 0.8), alignment: .leading)

                    Spacer(minLength: 8)

                    Button(action: { showUnavailable.toggle() }) {
                        HStack(spacing: 4) {
                            Image(systemName: showUnavailable ? "chevron.up" : "chevron.down")
                            Text(showUnavailable ? LocalizationService.shared.string("profiles.hide") : LocalizationService.shared.string("profiles.show"))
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
