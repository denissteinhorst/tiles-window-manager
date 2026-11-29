// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit
import Combine

// Notification to allow external components to switch the settings tab even when the window is already open
extension Notification.Name {
    static let switchSettingsTab = Notification.Name("SwitchSettingsTab")
    static let showAutoMappingModal = Notification.Name("ShowAutoMappingModal")
    // Fired when the user presses the Reset Settings button so dependent
    // UI components (like color preference sliders) can immediately update
    // their local @State values without waiting for store propagation.
    static let resetColorPreferences = Notification.Name("ResetColorPreferences")
}

struct SettingsView: View {
    @ObservedObject var profileController: ProfileListViewController
    @ObservedObject private var globalStore = GlobalStore.shared
    @ObservedObject private var debugStore = DebugStore.shared
    @ObservedObject private var colorStore = ColorStore.shared

    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    @State private var selectedTab: SettingsTab
    @State private var showRestartModal = false
    @State private var showAutoMapModal = false
    @State private var previousDebugState: Bool = false
    @State private var showWipeGeneralModal = false
    @State private var showWipeProfilesModal = false
    @State private var showWipeDatabaseModal = false
    @State private var escKeyMonitor: Any?
    // Reserved: additional state can be added here

    private let preferredInitialTab: SettingsTab?

    init(profileController: ProfileListViewController, preferredTab: SettingsTab? = nil) {
        self.profileController = profileController
        self.preferredInitialTab = preferredTab
        let global = GlobalStore.shared.global
        let debugAccessible = (global.isBasicDebugEnabled ?? false) && global.isAdvancedDebugEnabled
        let defaultTab: SettingsTab
        if let requested = preferredTab {
            if requested == .debug && !debugAccessible {
                defaultTab = .general
            } else {
                defaultTab = requested
            }
        } else if debugAccessible {
            defaultTab = .debug
        } else {
            defaultTab = .general
        }
        _selectedTab = State(initialValue: defaultTab)
    }

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .topLeading) {
            VisualEffectView(material: .windowBackground, blendingMode: .withinWindow)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                Divider()
                tabContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .animation(nil, value: selectedTab)
            }
            // Fill available space and keep content pinned to the top
            .frame(
                minWidth: 800,
                idealWidth: nil,
                maxWidth: .infinity,
                minHeight: 500,
                idealHeight: nil,
                maxHeight: .infinity,
                alignment: .topLeading
            )
            .tint(colorStore.accentColor)

            if showRestartModal {
                SettingsDebugModal(globalStore: globalStore, showModal: $showRestartModal)
            }
            if showAutoMapModal {
                AutoMappingModal(
                    onGenerate: {
                        ProfileListViewController.shared.createAutoMappedProfile()
                        showAutoMapModal = false
                        // Ensure Profiles tab remains active and visible
                        SettingsViewController.shared.ensureTab(.profiles)
                    },
                    onCancel: {
                        showAutoMapModal = false
                        SettingsViewController.shared.ensureTab(.profiles)
                    }
                )
            }
            if showWipeGeneralModal {
                WipeGeneralSettingsModal(showModal: $showWipeGeneralModal) {
                    performResetGeneral()
                }
            }
            if showWipeProfilesModal {
                WipeProfilesModal(showModal: $showWipeProfilesModal) {
                    performWipeProfiles()
                }
            }
            if showWipeDatabaseModal {
                WipeDatabaseModal(showModal: $showWipeDatabaseModal) {
                    handleWipeDatabase()
                }
            }
        }
        .alert(alertTitle, isPresented: $showAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(alertMessage)
        }
        // When the window appears or regains focus, recompute profile compatibility and enforce active profile fallback
        .onAppear {
            previousDebugState = globalStore.global.isAdvancedDebugEnabled
            SettingsViewController.currentSelectedTab = selectedTab
            // Initial refresh to ensure content reflects current monitor orientation
            profileController.refreshCompatibilityOnFocus()
            // Install ESC interceptor to close overlay modals instead of the window
            if escKeyMonitor == nil {
                escKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    // ESC keyCode = 53
                    if event.keyCode == 53 {
                        // Only handle ESC if the settings window is the key window
                        guard let keyWindow = NSApp.keyWindow,
                              keyWindow.identifier == Theme.Window.settings.identifier else {
                            return event // pass through if settings is not focused
                        }

                        if showAutoMapModal {
                            showAutoMapModal = false
                            return nil // consume
                        }
                        if showRestartModal {
                            // Mirror Cancel button behavior for Debug modal
                            GlobalStore.shared.updateDebugState(false)
                            DebugStore.shared.addMessage(
                                source: "SettingsView",
                                message: "Debug mode activation cancelled via ESC",
                                group: "Informal"
                            )
                            showRestartModal = false
                            return nil // consume
                        }
                        if showWipeGeneralModal {
                            showWipeGeneralModal = false
                            return nil // consume
                        }
                        if showWipeProfilesModal {
                            showWipeProfilesModal = false
                            return nil // consume
                        }
                        if showWipeDatabaseModal {
                            showWipeDatabaseModal = false
                            return nil // consume
                        }
                    }
                    return event
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .switchSettingsTab)) { notification in
            guard let raw = notification.userInfo?["tab"] as? String,
                  let target = SettingsTab(rawValue: raw) else { return }
            if selectedTab != target {
                selectedTab = target
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showAutoMappingModal)) { notification in
            if let hide = notification.userInfo?["hide"] as? Bool, hide {
                showAutoMapModal = false
            } else {
                showAutoMapModal = true
            }
        }
        .onChange(of: selectedTab) { _, newValue in
            SettingsViewController.currentSelectedTab = newValue
            if newValue == .profiles {
                // Switching into Profiles should also refresh availability
                profileController.refreshCompatibilityOnFocus()
            }
        }
        .onChange(of: globalStore.global.isAdvancedDebugEnabled) { _, newValue in
            if !previousDebugState && newValue {
                debugStore.addMessage(
                    source: "SettingsView",
                    message: "Debug mode enabled, preparing to restart application",
                    group: "System"
                )
                showRestartModal = true
            }
            previousDebugState = newValue
        }
        // Observe app/window activation to rerun compatibility checks when Settings gains focus again
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            profileController.refreshCompatibilityOnFocus()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notif in
            // Ensure this is the settings window before refreshing
            if let window = notif.object as? NSWindow, window.identifier == Theme.Window.settings.identifier {
                profileController.refreshCompatibilityOnFocus()
            }
        }
        .onDisappear {
            if let m = escKeyMonitor { NSEvent.removeMonitor(m); escKeyMonitor = nil }
        }
        // Respond to screen configuration changes (orientation/resolution/display add/remove)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            profileController.refreshCompatibilityOnFocus()
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(spacing: 8) {
            HStack {
                Text(LocalizationService.shared.string("settings.title"))
                    .font(.title2)
                    .bold()
                Spacer()
                SettingsTabView(selectedTab: $selectedTab)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 12)
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .general:
            generalTab
        case .backup:
            BackupView(profileController: profileController)
        case .profiles:
            ProfilesView(controller: profileController)
        case .debug:
            DebugView()
        }
    }

    private var generalTab: some View {
        ScrollView {
            VStack(spacing: 16) {
                SettingsLanguageSection()
                SettingsInputSection(globalStore: globalStore)
                SettingsProfileCyclingShortcutSection(globalStore: globalStore)
                SettingsColorPreferenceSection(profileController: profileController)
                SettingsDebugSection(globalStore: globalStore)

                HStack {
                    Button(LocalizationService.shared.string("settings.reset_general")) { showWipeGeneralModal = true }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.gray.opacity(0.15))
                        .cornerRadius(6)
                        .foregroundColor(.primary)
                        .onHoverShowPointer()
                    Button(LocalizationService.shared.string("settings.reset_profiles")) { showWipeProfilesModal = true }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.gray.opacity(0.15))
                        .cornerRadius(6)
                        .foregroundColor(.primary)
                        .onHoverShowPointer()
                    Button(LocalizationService.shared.string("settings.factory_reset")) { showWipeDatabaseModal = true }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.gray.opacity(0.15))
                        .cornerRadius(6)
                        .foregroundColor(.primary)
                        .onHoverShowPointer()
                    Spacer()
                    Button {
                        showHelpContextMenu()
                    } label: {
                        Image(systemName: "graduationcap.fill")
                            .font(.system(size: 18))
                    }
                    .buttonStyle(.borderless)
                    .help(LocalizationService.shared.string("settings.reopen_onboarding_help"))
                    .onHoverShowPointer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .padding(.top, 16)
        }
    }

    // MARK: - Actions

    private func showHelpContextMenu() {
        let menu = NSMenu()

        // TilesWM Website (FAQ)
        let websiteItem = NSMenuItem(
            title: "TilesWM Website (FAQ)",
            action: #selector(SettingsViewCoordinator.openWebsite),
            keyEquivalent: ""
        )
        websiteItem.target = SettingsViewCoordinator.shared
        if let image = NSImage(systemSymbolName: "arrow.up.right.square", accessibilityDescription: "Open Website") {
            let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
            websiteItem.image = image.withSymbolConfiguration(cfg)
        }
        menu.addItem(websiteItem)

        // Feedback Hub
        let feedbackItem = NSMenuItem(
            title: "Feedback Hub",
            action: #selector(SettingsViewCoordinator.openFeedbackHub),
            keyEquivalent: ""
        )
        feedbackItem.target = SettingsViewCoordinator.shared
        if let image = NSImage(systemSymbolName: "arrow.up.right.square", accessibilityDescription: "Open Feedback Hub") {
            let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
            feedbackItem.image = image.withSymbolConfiguration(cfg)
        }
        menu.addItem(feedbackItem)

        menu.addItem(.separator())

        // Revisit Onboarding
        let onboardingItem = NSMenuItem(
            title: "Revisit Onboarding",
            action: #selector(SettingsViewCoordinator.reopenOnboarding),
            keyEquivalent: ""
        )
        onboardingItem.target = SettingsViewCoordinator.shared
        menu.addItem(onboardingItem)

        // Show menu at mouse location
        let mouseLocation = NSEvent.mouseLocation
        menu.popUp(positioning: nil, at: mouseLocation, in: nil)
    }

    private func performResetGeneral() {
        EventTapManager.shared.endPreviousProfileShortcutCapture()
        EventTapManager.shared.endNextProfileShortcutCapture()
        globalStore.resetSettingsToDefaults()
        ColorStore.shared.updateAccentColor(for: DefaultConfiguration.accentColorPreference)

        let profileStore = ProfileStore.shared
        profileStore.profiles.forEach { profile in
            var updated = profile
            updated.overlayOpacity = DefaultConfiguration.overlayOpacity
            updated.tileOverlayOpacity = DefaultConfiguration.tileOverlayOpacity
            profileStore.updateProfile(updated)
        }

        NotificationCenter.default.post(name: .resetColorPreferences, object: nil)

        showWipeGeneralModal = false
        debugStore.addMessage(
            source: "SettingsView",
            message: "Settings reset to defaults",
            group: "Informal"
        )
        presentAlert(title: LocalizationService.shared.string("settings.reset_title"), message: LocalizationService.shared.string("settings.reset_message"))
    }

    private func handleReopenOnboarding() {
        // Reset onboarding suppression if it was set
        if globalStore.suppressOnboarding {
            globalStore.updateSuppressOnboarding(false)
            debugStore.addMessage(
                source: "SettingsView",
                message: "Onboarding suppression reset",
                group: "Informal"
            )
        }

        // Defer opening the onboarding window to prevent scroll jumping in the current view
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            do {
                try OnboardingWindowController.shared.showWindow()
                if let win = OnboardingWindowController.shared.currentWindow {
                    // Ensure the app is active and Onboarding becomes key and first responder
                    NSApp.activate(ignoringOtherApps: true)
                    win.makeKeyAndOrderFront(nil)
                    win.makeFirstResponder(win.contentView)
                }
                DebugStore.shared.addMessage(
                    source: "SettingsView",
                    message: "Onboarding window reopened",
                    group: "Informal"
                )
            } catch {
                DebugStore.shared.addMessage(
                    source: "SettingsView",
                    message: "Failed to reopen onboarding: \(error.localizedDescription)",
                    group: "Error"
                )
                // Note: Cannot show alert from async context without self reference
            }
        }
    }

    private func performWipeProfiles() {
        do {
            try DatabaseService.shared.wipeProfiles()
            showWipeProfilesModal = false
            debugStore.addMessage(
                source: "SettingsView",
                message: "All profiles deleted",
                group: "Profiles"
            )
            presentAlert(title: LocalizationService.shared.string("common.status.success"), message: LocalizationService.shared.string("settings.profiles_wiped_message"))
        } catch {
            presentAlert(title: LocalizationService.shared.string("common.status.error"), message: error.localizedDescription)
        }
    }

    private func handleWipeDatabase() {
        showWipeDatabaseModal = false
        // Close Settings immediately after user confirms
        DispatchQueue.main.async {
            SettingsViewController.shared.currentWindow?.close()
        }

        // Perform the wipe in the background to avoid blocking UI teardown
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try DatabaseService.shared.wipeDatabase()
                DispatchQueue.main.async {
                    ColorStore.shared.updateAccentColor(for: DefaultConfiguration.accentColorPreference)
                    debugStore.addMessage(
                        source: "SettingsView",
                        message: "Database wiped and recreated",
                        group: "Lifecycle"
                    )
                }
            } catch {
                DispatchQueue.main.async {
                    DebugStore.shared.addMessage(
                        source: "SettingsView",
                        message: "Failed to wipe database during factory reset: \(error.localizedDescription)",
                        group: "Error"
                    )
                }
            }
        }

        // Open and focus the Onboarding window after a brief delay (approx. one second)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            do {
                try OnboardingWindowController.shared.showWindow()
                if let win = OnboardingWindowController.shared.currentWindow {
                    win.makeKeyAndOrderFront(nil)
                    NSApp.activate(ignoringOtherApps: true)
                }
            } catch {
                DebugStore.shared.addMessage(
                    source: "SettingsView",
                    message: "Failed to open onboarding after factory reset: \(error.localizedDescription)",
                    group: "Error"
                )
            }
        }
    }

    private func presentAlert(title: String, message: String) {
        alertTitle = title
        alertMessage = message
        showAlert = true
    }
}

// MARK: - Settings View Coordinator
/// Coordinator to handle menu item actions for SettingsView context menu
class SettingsViewCoordinator {
    static let shared = SettingsViewCoordinator()
    private init() {}

    @objc func openWebsite() {
        if let url = URL(string: "https://denissteinhorst.github.io/tiles-window-manager/#faq") {
            NSWorkspace.shared.open(url)
            DebugStore.shared.addMessage(
                source: "SettingsViewCoordinator",
                message: "Opened TilesWM website",
                group: "Informal"
            )
        }
    }

    @objc func openFeedbackHub() {
        if let url = URL(string: "https://github.com/denissteinhorst/tiles-window-manager/issues") {
            NSWorkspace.shared.open(url)
            DebugStore.shared.addMessage(
                source: "SettingsViewCoordinator",
                message: "Opened Feedback Hub",
                group: "Informal"
            )
        }
    }

    @objc func reopenOnboarding() {
        // Reset onboarding suppression if it was set
        let globalStore = GlobalStore.shared
        if globalStore.suppressOnboarding {
            globalStore.updateSuppressOnboarding(false)
            DebugStore.shared.addMessage(
                source: "SettingsViewCoordinator",
                message: "Onboarding suppression reset",
                group: "Informal"
            )
        }

        // Defer opening the onboarding window to prevent scroll jumping
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            do {
                try OnboardingWindowController.shared.showWindow()
                if let win = OnboardingWindowController.shared.currentWindow {
                    // Ensure the app is active and Onboarding becomes key and first responder
                    NSApp.activate(ignoringOtherApps: true)
                    win.makeKeyAndOrderFront(nil)
                    win.makeFirstResponder(win.contentView)
                }
                DebugStore.shared.addMessage(
                    source: "SettingsViewCoordinator",
                    message: "Onboarding window reopened via context menu",
                    group: "Informal"
                )
            } catch {
                DebugStore.shared.addMessage(
                    source: "SettingsViewCoordinator",
                    message: "Failed to reopen onboarding: \(error.localizedDescription)",
                    group: "Error"
                )
            }
        }
    }
}
