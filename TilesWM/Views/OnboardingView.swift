// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import Combine
import AppKit
import UserNotifications

struct OnboardingView: View {
    @ObservedObject private var globalStore = GlobalStore.shared
    @ObservedObject private var colorStore = ColorStore.shared
    @ObservedObject private var profileStore = ProfileStore.shared
    @ObservedObject private var focusModel: OnboardingFocusModel

    private let autostartService = AutostartService.shared
    private let notificationService = NotificationService.shared
    private let onCloseRequested: () -> Void

    @State private var doNotShowAgain: Bool
    @State private var disableAnimations: Bool = GlobalStore.shared.animationsDisabled
    @State private var step3Completed: Bool = false
    @State private var showCompletionScreen: Bool = false
    @State private var escKeyMonitor: Any?
    @State private var autostartState: AutostartService.State = AutostartService.shared.state
    @State private var notificationStatus: UNAuthorizationStatus? = NotificationService.shared.authorizationStatus
    @State private var autostartSkipped: Bool = false
    @State private var notificationsSkipped: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(focusModel: OnboardingFocusModel, onCloseRequested: @escaping () -> Void) {
        self.focusModel = focusModel
        self.onCloseRequested = onCloseRequested
        _doNotShowAgain = State(initialValue: GlobalStore.shared.suppressOnboarding)
    }

    var body: some View {
        let isFocused = focusModel.isFocused
        let primaryAccent = colorStore.accentColor
        let accent = isFocused ? primaryAccent : Color.secondary.opacity(0.6)
        let completionAction = {
            globalStore.updateSuppressOnboarding(true)
            onCloseRequested()
        }
        return ZStack {
            OnboardingBackground(
                accent: primaryAccent,
                isFocused: isFocused,
                disableAnimations: disableAnimations
            )

            OnboardingScaler(
                accent: isFocused ? primaryAccent : .secondary,
                disableAnimations: disableAnimations,
                reduceMotion: reduceMotion
            ) {
                if showCompletionScreen {
                    OnboardingCompletionScreen(
                        accent: accent,
                        onPrimaryAction: completionAction
                    )
                } else {
                    onboardingContent(accent: accent, isFocused: isFocused)
                }
            }
        }
        .instantTooltipHost()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .onAppear {
            installEscMonitorIfNeeded()
            autostartService.refreshStatus()
            notificationService.refreshAuthorizationStatus()
        }
        .onDisappear {
            removeEscMonitor()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Refresh permission statuses when the app becomes active (user returns from System Settings)
            autostartService.refreshStatus()
            notificationService.refreshAuthorizationStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: .windowTileApplied)) { notification in
            handleTileApplied(notification)
        }
        .onReceive(autostartService.statePublisher.receive(on: RunLoop.main)) { newState in
            autostartState = newState
            if newState == .enabled { autostartSkipped = false }
        }
        .onReceive(notificationService.authorizationStatusPublisher.receive(on: RunLoop.main)) { status in
            notificationStatus = status
            if case .some(.authorized) = status { notificationsSkipped = false }
            if case .some(.provisional) = status { notificationsSkipped = false }
        }
        .onReceive(globalStore.$suppressOnboarding) { newValue in
            if newValue != doNotShowAgain {
                doNotShowAgain = newValue
            }
        }
        .onReceive(globalStore.$animationsDisabled) { newValue in
            if newValue != disableAnimations {
                disableAnimations = newValue
            }
        }
        .onChange(of: doNotShowAgain) { _, newValue in
            globalStore.updateSuppressOnboarding(newValue)
        }
        .onChange(of: disableAnimations) { _, newValue in
            GlobalStore.shared.updateAnimationsDisabled(newValue)
        }
    }

    private func onboardingContent(accent: Color, isFocused: Bool) -> some View {
        let heroToQuickStartSpacing: CGFloat = 12
        let language = globalStore.global.language ?? .english
        let permissionModels = permissionRows

    let openProfiles: () -> Void = { openSettings(tab: .profiles) }

        return VStack(alignment: .leading, spacing: heroToQuickStartSpacing) {
            OnboardingHeroBanner(
                accent: accent,
                language: language,
                onLanguageChange: { globalStore.updateLanguage($0) },
                onHeroIconTapped: { handleTileApplied(Notification(name: .windowTileApplied)) }
            )

            OnboardingQuickStepper(
                accent: accent,
                disableAnimations: disableAnimations,
                isFocused: isFocused,
                coreSetupComplete: coreSetupComplete,
                hasProfile: hasProfile,
                hasProfileWithTiles: hasProfileWithTiles,
                step3Completed: step3Completed,
                permissionRows: permissionModels,
                onOpenProfiles: openProfiles,
                utilityKey: globalStore.settings.utilityKey
            )

            Spacer(minLength: 0)

            OnboardingOptions(
                disableAnimations: $disableAnimations,
                doNotShowAgain: $doNotShowAgain,
                onSkip: onCloseRequested
            )
        }
        .frame(width: Theme.Window.onboarding.width, alignment: .topLeading)
    }

    private var permissionRows: [OnboardingPermissionRow.Model] {
        let input = OnboardingPermissionBuilder.Input(
            accessibilityGranted: accessibilityGranted,
            autostartState: autostartState,
            autostartSkipped: autostartSkipped,
            notificationStatus: notificationStatus,
            notificationsSkipped: notificationsSkipped,
            requestAccessibility: requestAccessibilityPermission,
            requestAutostart: requestAutostart,
            requestNotifications: requestNotifications,
            skipAutostart: { autostartSkipped = true },
            skipNotifications: { notificationsSkipped = true }
        )
        // Note: This computed property will automatically re-evaluate when any of its dependencies change,
        // including notificationStatus, autostartState, and the skip flags.
        return OnboardingPermissionBuilder.makeRows(from: input)
    }

    private var accessibilityGranted: Bool { globalStore.global.hasAccessibilityPerm }

    private var autostartRequirementMet: Bool {
        if autostartSkipped { return true }
        return autostartState == .enabled
    }

    private var notificationsReady: Bool {
        if notificationsSkipped { return true }
        guard let status = notificationStatus else { return false }
        switch status {
        case .authorized, .provisional:
            return true
        default:
            return false
        }
    }

    private var coreSetupComplete: Bool {
        accessibilityGranted && autostartRequirementMet && notificationsReady
    }

    private var hasProfile: Bool {
        !profileStore.profiles.isEmpty
    }

    private var hasProfileWithTiles: Bool {
        profileStore.profiles.contains { profile in
            profile.monitors.contains { monitor in
                !monitor.tiles.isEmpty
            }
        }
    }

    private func requestAccessibilityPermission() {
        AccessibilityHelper.shared.requestAccessibilityPermissionAndOpenSettings()
    }

    private func requestAutostart() {
        autostartSkipped = false
        switch autostartState {
        case .enabled, .unavailable:
            return
        case .requiresApproval:
            autostartService.openLoginItemsSettings()
        default:
            autostartService.enableAutostart { result in
                if case .success(let state) = result, state == .requiresApproval {
                    autostartService.openLoginItemsSettings()
                }
                if case .success(let state) = result, state == .enabled {
                    autostartSkipped = false
                }
            }
        }
    }

    private func requestNotifications() {
        notificationsSkipped = false
        switch notificationStatus {
        case .some(.authorized), .some(.provisional):
            return
        case .some(.denied):
            notificationService.openNotificationSettingsPanel()
        default:
            notificationService.requestAuthorization { granted in
                if !granted {
                    notificationService.openNotificationSettingsPanel()
                }
                if granted {
                    notificationsSkipped = false
                }
            }
        }
    }

    private func handleTileApplied(_: Notification) {
        step3Completed = true

        guard !showCompletionScreen else { return }

        let shouldAnimate = !(disableAnimations || !focusModel.isFocused)
        if shouldAnimate {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.82, blendDuration: 0.2)) {
                showCompletionScreen = true
            }
        } else {
            showCompletionScreen = true
        }
    }

    private func installEscMonitorIfNeeded() {
        guard escKeyMonitor == nil else { return }
        escKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53 else { return event }
            if let keyWindow = NSApp.keyWindow, keyWindow.identifier == Theme.Window.onboarding.identifier {
                onCloseRequested()
                return nil
            }
            return event
        }
    }

    private func removeEscMonitor() {
        if let monitor = escKeyMonitor {
            NSEvent.removeMonitor(monitor)
            escKeyMonitor = nil
        }
    }

    private func openSettings(tab: SettingsTab) {
        do {
            try SettingsViewController.shared.showWindow(initialTab: tab)
        } catch {
            SettingsViewController.shared.ensureTab(tab)
        }
        SettingsViewController.shared.ensureTab(tab)
    }
}
