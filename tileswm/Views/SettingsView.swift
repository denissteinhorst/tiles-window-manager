import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Combine

// Notification to allow external components to switch the settings tab even when the window is already open
extension Notification.Name {
    static let switchSettingsTab = Notification.Name("SwitchSettingsTab")
}

struct SettingsView: View {
    @ObservedObject var profileController: ProfileListViewController
    @ObservedObject private var globalStore = GlobalStore.shared
    @ObservedObject private var debugStore = DebugStore.shared
    @ObservedObject private var colorStore = ColorStore.shared
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    @State private var selectedTab = SettingsTab.general
    @State private var showRestartModal = false
    @State private var previousDebugState: Bool = false
    @State private var showWipeProfilesModal = false

    private let forcedInitialTab: SettingsTab?

    init(profileController: ProfileListViewController, initialTab: SettingsTab? = nil) {
        self.profileController = profileController
        self.forcedInitialTab = initialTab
        if let initial = initialTab {
            _selectedTab = State(initialValue: initial)
        } else {
            // Default logic: Debug tab if debug mode, else General (NOT Profiles)
            _selectedTab = State(initialValue: GlobalStore.shared.global.isDebug ? .debug : .general)
        }
    }

    private func handleBackup() {
        BackupService.shared.backup(profiles: profileController.profiles) { success, message in
            alertTitle = success ? "🟢Success" : "🟢Backup Failed"
            alertMessage = message
            showAlert = true
        }
    }

    private func handleRestore() {
        BackupService.shared.restore { result in
            switch result {
            case .success(let profiles):
                let profileStore = ProfileStore.shared
                profileController.profiles.forEach { profile in
                    profileStore.deleteProfile(profile)
                }
                profiles.forEach { profile in
                    profileStore.createProfile(profile)
                }
                if let firstProfile = profiles.first {
                    profileController.setActiveProfile(firstProfile)
                }
                alertTitle = "Success"
                alertMessage = "🟢Backup restored successfully (profiles + settings)."
            case .failure(let error):
                alertTitle = "🟢Restore Failed"
                alertMessage = error.localizedDescription
            }
            showAlert = true
        }
    }

    private func handleReset() {
        // Ensure any ongoing shortcut capture is terminated so global shortcut becomes active immediately
    EventTapManager.shared.endProfileManagerShortcutCapture()

        // Reset core settings
        globalStore.updateUtilityKey(.leftShift)
        globalStore.updateDebounceDelay(0.25)
        globalStore.updateDebugState(false)

    // Force re-assignment of the Profile Manager shortcut even if it was already set to same combo
        // by clearing first (avoids potential stale state in observers)
    globalStore.updateProfileManagerShortcut(nil)

        // Set default Profile Manager shortcut to CMD+SHIFT+D (keyCode 2 on macOS ANSI/ISO)
        let desiredChar: Character = "d"
        let dKeyCode: UInt16 = 2 // known hardware code for 'D'
        // Even if dynamic lookup fails, we still apply the fallback 2 to ensure a default exists.
        if KeyCodeLookup.keyCode(for: desiredChar) == nil {
            DebugStore.shared.addMessage(
                source: "SettingsView",
                message: "Dynamic key lookup for 'd' failed; using fallback keyCode 2.",
                group: "Informal"
            )
        }
        let defaultShortcut = ProfileManagerShortcut(keyCode: dKeyCode, modifiers: [.command, .shift], character: String(desiredChar))
        globalStore.updateProfileManagerShortcut(defaultShortcut)
        DebugStore.shared.addMessage(
            source: "SettingsView",
            message: "Settings reset to defaults (utility key, debounce, debug mode, profile manager shortcut CMD+SHIFT+D using keyCode 2)",
            group: "Informal"
        )
    }

    private func handleWipeProfiles() {
        let profileStore = ProfileStore.shared
        profileController.profiles.forEach { profile in
            profileStore.deleteProfile(profile)
        }
        showWipeProfilesModal = false
        alertTitle = "Success"
        alertMessage = "🟢All profile data has been wiped."
        showAlert = true
    }

    private func openURL(_ urlString: String) {
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }

    // Dynamic tab content (always fresh so state reflects GlobalStore changes immediately)
    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .general:
            ScrollView {
                VStack(spacing: 16) {
                    SettingsInputSection(globalStore: globalStore)
                    SettingsProfileManagerShortcutSection(globalStore: globalStore)
                    SettingsLanguageSection()
                    SettingsColorPreferenceSection(profileController: profileController)
                    SettingsDebugSection(globalStore: globalStore)

                    HStack {
                        Button(action: handleReset) {
                            Text("🟢Reset Settings")
                        }
                        .onHoverShowPointer()
                        Button(action: { showWipeProfilesModal = true }) {
                            Text("🟢Wipe profiles data")
                        }
                        .onHoverShowPointer()
                        Spacer()
                        Button(action: { openURL("http://steinhorst.dev") }) {
                            Image(systemName: "questionmark.circle")
                        }
                        .onHoverShowPointer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }
            }
        case .backup:
            BackupView(profileController: profileController)
        case .profiles:
            ProfilesView(controller: profileController)
        case .debug:
            DebugView()
        }
    }

    var body: some View {
        ZStack {
            VStack {
                // Tab Navigation
                HStack {
                    Text("🟢 Settings")
                        .font(.title2)
                        .padding(.leading)
                    Spacer()
                    SettingsTabView(selectedTab: $selectedTab)
                        .padding(.trailing)
                }
                .padding(.top)

                Divider()

                tabContent
            }
            .frame(minWidth: 800, minHeight: 950)
            .accentColor(colorStore.accentColor)
            .alert(alertTitle, isPresented: $showAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(alertMessage)
            }
            .onAppear {
                previousDebugState = globalStore.global.isDebug
                // Only auto-switch to debug tab if no forced initial tab was provided
                if forcedInitialTab == nil, globalStore.global.isDebug, selectedTab != .debug {
                    selectedTab = .debug
                }
                SettingsViewController.currentSelectedTab = selectedTab
            }
            .onChange(of: globalStore.global.isDebug) { oldValue, newValue in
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
            // Listen for external tab switch requests
            .onReceive(NotificationCenter.default.publisher(for: .switchSettingsTab)) { notification in
                if let raw = notification.userInfo?["tab"] as? String, let tab = SettingsTab(rawValue: raw) {
                    if selectedTab != tab { selectedTab = tab }
                }
            }
            .onChange(of: selectedTab) { _, newValue in
                SettingsViewController.currentSelectedTab = newValue
            }
            // No need for onChange; content is recomputed dynamically

            if showRestartModal {
                SettingsDebugModal(
                    globalStore: globalStore,
                    showModal: $showRestartModal
                )
            }

            if showWipeProfilesModal {
                WipeProfilesModal(
                    showModal: $showWipeProfilesModal,
                    onConfirm: handleWipeProfiles
                )
            }
        }
    }

    // Measurement + dynamic resize removed per simplified requirement
}

struct GlobalStateRow: View {
    let key: String
    let value: Any?

    private func formatValue(_ value: Any?) -> String {
        switch value {
        case let bool as Bool:
            return bool ? "true" : "false"
        case let uuid as UUID:
            return uuid.uuidString
        case let key as UtilityKey:
            return key.displayName
        case .none:
            return "nil"
        default:
            return String(describing: value ?? "nil")
        }
    }

    var body: some View {
        HStack(alignment: .top) {
            Text(key)
                .foregroundColor(Color(red: 0.4, green: 0.8, blue: 1.0))
                .frame(width: 140, alignment: .leading)
            Text(formatValue(value))
                .foregroundColor(Color(red: 1.0, green: 0.6, blue: 0.0))
            Spacer()
        }
        .font(.system(.body, design: .monospaced))
    }
}

// Add this helper view to improve lazy loading
struct LazyView<Content: View>: View {
    let content: Content

    var body: some View {
        content
    }
}
