import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Combine

struct SettingsView: View {
    @ObservedObject var profileController: ProfileListViewController
    @ObservedObject private var globalStore = GlobalStore.shared
    @ObservedObject private var debugStore = DebugStore.shared
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    @State private var selectedTab = SettingsTab.general
    @State private var showRestartModal = false
    @State private var previousDebugState: Bool = false
    @State private var content: AnyView = AnyView(EmptyView())
    @State private var generalContent: AnyView?
    @State private var profilesContent: AnyView?
    @State private var debugContent: AnyView?
    @State private var showWipeProfilesModal = false

    init(profileController: ProfileListViewController) {
        self.profileController = profileController
        _selectedTab = State(initialValue: GlobalStore.shared.global.isDebug ? .debug : .general)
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
                alertMessage = "🟢Profile data has been restored successfully."
            case .failure(let error):
                alertTitle = "🟢Restore Failed"
                alertMessage = error.localizedDescription
            }
            showAlert = true
        }
    }

    private func handleReset() {
        // Ensure any ongoing shortcut capture is terminated so global shortcut becomes active immediately
        EventTapManager.shared.endProfileEditorShortcutCapture()

        // Reset core settings
        globalStore.updateUtilityKey(.leftShift)
        globalStore.updateDebounceDelay(0.25)
        globalStore.updateDebugState(false)

        // Force re-assignment of the Profile Editor shortcut even if it was already set to same combo
        // by clearing first (avoids potential stale state in observers)
        globalStore.updateProfileEditorShortcut(nil)

        // Dynamically resolve key code for "ö" on current keyboard layout to avoid hard-coded (layout dependent) codes.
        let desiredChar: Character = "ö"
        if let dynamicKeyCode = KeyCodeLookup.keyCode(for: desiredChar) {
            let defaultShortcut = ProfileEditorShortcut(keyCode: dynamicKeyCode, modifiers: [.command, .shift], character: String(desiredChar))
            globalStore.updateProfileEditorShortcut(defaultShortcut)
            DebugStore.shared.addMessage(
                source: "SettingsView",
                message: "Settings reset to defaults (utility key, debounce, debug mode, profile editor shortcut CMD+SHIFT+Ö using keyCode \(dynamicKeyCode))",
                group: "Informal"
            )
        } else {
            // If we cannot resolve the key (layout might not have it), leave shortcut unset so user can choose.
            DebugStore.shared.addMessage(
                source: "SettingsView",
                message: "Settings reset to defaults (utility key, debounce, debug mode). Default Ö shortcut not set because key not found in current layout.",
                group: "Informal"
            )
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

    private func updateContent() {
        switch selectedTab {
        case .general:
            if generalContent == nil {
                generalContent = AnyView(
                    ScrollView {
                        VStack(spacing: 16) {
                            SettingsInputSection(globalStore: globalStore)
                            SettingsProfileEditorShortcutSection(globalStore: globalStore)
                            SettingsLanguageSection()
                            SettingsDebugSection(globalStore: globalStore)

                            HStack {
                                Spacer()
                                Button(action: handleReset) {
                                    Text("🟢Reset Settings")
                                }
                                .onHoverShowPointer()
                                Button(action: {
                                    showWipeProfilesModal = true
                                }) {
                                    Text("🟢Wipe profiles data")
                                }
                                .onHoverShowPointer()

                                Button(action: {
                                    openURL("http://steinhorst.dev")
                                }) {
                                    Image(systemName: "questionmark.circle")
                                }
                                .padding(.leading, 8)
                                .onHoverShowPointer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                            .padding(.bottom, 16)
                        }
                    }
                )
            }
            content = generalContent ?? AnyView(EmptyView())
        case .profiles:
            if profilesContent == nil {
                profilesContent = AnyView(BackupView(profileController: profileController))
            }
            content = profilesContent ?? AnyView(EmptyView())
        case .debug:
            if debugContent == nil {
                debugContent = AnyView(DebugView())
            }
            content = debugContent ?? AnyView(EmptyView())
        }
    }

    var body: some View {
        ZStack {
            VStack {
                // Tab Navigation
                HStack {
                    HStack {
                        Text("\(selectedTab.title)")
                        Text("🟢 Settings")
                    }
                    .font(.title2)
                    .padding(.leading)
                    Spacer()
                    SettingsTabView(selectedTab: $selectedTab)
                        .padding(.trailing)
                }
                .padding(.top)

                Divider()

                LazyView(content: content)
            }
            .frame(minWidth: 800, minHeight: 600)
            .alert(alertTitle, isPresented: $showAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(alertMessage)
            }
            .onAppear {
                updateContent()
                previousDebugState = globalStore.global.isDebug
                if globalStore.global.isDebug {
                    selectedTab = .debug
                    DispatchQueue.main.async {
                        NSApp.activate(ignoringOtherApps: true)
                        if let window = NSApp.windows.first(where: { $0.title == "🟢Settings" }) {
                            window.makeKeyAndOrderFront(nil)
                        }
                    }
                }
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
            .onChange(of: selectedTab) { _, _ in
                updateContent()
            }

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
