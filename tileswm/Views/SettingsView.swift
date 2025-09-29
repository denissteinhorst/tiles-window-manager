import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Combine

// Notification to allow external components to switch the settings tab even when the window is already open
extension Notification.Name {
    static let switchSettingsTab = Notification.Name("SwitchSettingsTab")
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
    @State private var selectedTab = SettingsTab.general
    @State private var showRestartModal = false
    @State private var previousDebugState: Bool = false
    @State private var showWipeProfilesModal = false

    // Fixed header (title + tabs + divider) height to prevent compression when user
    // drags window aggressively toward (or momentarily below) min height.
    private let headerFixedHeight: CGFloat = 60

    private let forcedInitialTab: SettingsTab?

    init(profileController: ProfileListViewController, initialTab: SettingsTab? = nil) {
        self.profileController = profileController
        self.forcedInitialTab = initialTab
        if let initial = initialTab {
            // If caller asked for debug but basic debug is disabled, fall back to general
            if initial == .debug && !(GlobalStore.shared.global.isBasicDebugEnabled ?? false) {
                _selectedTab = State(initialValue: .general)
            } else {
                _selectedTab = State(initialValue: initial)
            }
        } else {
            // Default logic: go to debug tab only if basic debug AND advanced debug are enabled
            let g = GlobalStore.shared.global
            if (g.isBasicDebugEnabled ?? false) && g.isAdvancedDebugEnabled {
                _selectedTab = State(initialValue: .debug)
            } else {
                _selectedTab = State(initialValue: .general)
            }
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
        globalStore.updateUtilityKey(DefaultConfiguration.utilityKey)
        globalStore.updateDebounceDelay(DefaultConfiguration.debounceDelay)
    globalStore.updateDebugState(DefaultConfiguration.debugMode)
    globalStore.updateBasicDebugEnabled(DefaultConfiguration.basicDebugMode)
        globalStore.updateLanguage(DefaultConfiguration.language)

    // Force re-assignment of the Profile Manager shortcut even if it was already set to same combo
        // by clearing first (avoids potential stale state in observers)
    globalStore.updateProfileManagerShortcut(nil)

        // Set default Profile Manager shortcut to CMD+SHIFT+D (keyCode 2 on macOS ANSI/ISO)
    // Use explicit desired character to avoid accessing private properties of the shortcut type
    let desiredChar: Character = "d"
        if KeyCodeLookup.keyCode(for: desiredChar) == nil {
            DebugStore.shared.addMessage(
                source: "SettingsView",
                message: "Dynamic key lookup for 'd' failed; using fallback keyCode 2.",
                group: "Informal"
            )
        }
        globalStore.updateProfileManagerShortcut(DefaultConfiguration.profileManagerShortcut)
        DebugStore.shared.addMessage(
            source: "SettingsView",
            message: "Settings reset to defaults (utility key: Left Shift, release delay: \(String(format: "%.2f", DefaultConfiguration.debounceDelay)), debug mode: OFF, language: English, profile manager shortcut CMD+SHIFT+D, overlay opacity: \(String(format: "%.2f", DefaultConfiguration.overlayOpacity)), highlight opacity: \(String(format: "%.2f", DefaultConfiguration.tileOverlayOpacity)))",
            group: "Informal"
        )

        // Reset per-profile visual sliders (overlay + tile highlight) to default values
        if var active = profileController.profiles.first(where: { $0.isActive }) ?? profileController.profiles.first {
            var mutated = active
            mutated.overlayOpacity = DefaultConfiguration.overlayOpacity
            mutated.tileOverlayOpacity = DefaultConfiguration.tileOverlayOpacity
            mutated.accentColorPreference = DefaultConfiguration.accentColorPreference
            profileController.updateProfile(mutated)
            // Also force accent color store back to system so UI reflects default immediately
            ColorStore.shared.updateAccentColor(for: DefaultConfiguration.accentColorPreference)
            DebugStore.shared.addMessage(
                source: "SettingsView",
                message: "Overlay opacity reset to \(String(format: "%.2f", DefaultConfiguration.overlayOpacity)); tile highlight opacity reset to \(String(format: "%.2f", DefaultConfiguration.tileOverlayOpacity)); accent color preference set to system",
                group: "Informal"
            )
            // Proactively broadcast on next run loop tick so dependent views see updated profile first
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .resetColorPreferences, object: nil)
            }
        }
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
                    // Ordered: Language, Input Settings, Color Preferences, Profile Manager Shortcut, Advanced Debugging Mode
                    SettingsLanguageSection()
                    SettingsInputSection(globalStore: globalStore)
                    SettingsColorPreferenceSection(profileController: profileController)
                    SettingsProfileManagerShortcutSection(globalStore: globalStore)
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
                .padding(.top, 16)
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
                // Header (non-resizable vertically)
                VStack(spacing: 0) {
                    HStack(alignment: .center) {
                        Text("🟢 Settings")
                            .font(.title2)
                            .padding(.leading)
                        Spacer()
                        SettingsTabView(selectedTab: $selectedTab)
                            .padding(.trailing)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: headerFixedHeight - 1) // leave 1pt for divider
                    Divider()
                }
                .frame(minHeight: headerFixedHeight, maxHeight: headerFixedHeight)
                .layoutPriority(2) // Ensure header resists vertical compression

                // Main dynamic content area – absorbs all compression first
                tabContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .layoutPriority(0)
            }
            .frame(minWidth: 800, minHeight: 500, maxHeight: 935)
            // Width is fixed via window constraints; allow height to expand within bounds
            .accentColor(colorStore.accentColor) // Legacy modifier for older APIs still in use
            .tint(colorStore.accentColor) // Ensure pickers, sliders etc. adopt custom accent
            .alert(alertTitle, isPresented: $showAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(alertMessage)
            }
            .onAppear {
                previousDebugState = globalStore.global.isAdvancedDebugEnabled
                // Only auto-switch to debug tab if no forced initial tab was provided
                if forcedInitialTab == nil,
                   (globalStore.global.isBasicDebugEnabled ?? false),
                   globalStore.global.isAdvancedDebugEnabled,
                   selectedTab != .debug {
                    selectedTab = .debug
                }
                SettingsViewController.currentSelectedTab = selectedTab
            }
            .onChange(of: globalStore.global.isAdvancedDebugEnabled) { oldValue, newValue in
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
