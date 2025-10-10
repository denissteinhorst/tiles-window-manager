import SwiftUI

struct SettingsDebugSection: View {
    @ObservedObject private var globalStore: GlobalStore
    // Observe color store so toggle reflects live accent changes (including system accent)
    @ObservedObject private var colorStore = ColorStore.shared
    // Basic debugging flag is persisted in Global (isBasicDebugEnabled) so that the
    // Debug tab visibility survives restarts.
    @State private var basicDebugEnabled: Bool = false

    init(globalStore: GlobalStore) {
        self.globalStore = globalStore
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Primary (basic) debugging enable toggle
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center) {
                    Text("🟢Debugging Mode")
                        .font(Theme.Typography.sectionTitle)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { globalStore.global.isBasicDebugEnabled ?? false },
                        set: { newValue in
                            basicDebugEnabled = newValue
                            globalStore.updateBasicDebugEnabled(newValue)
                        }
                    ))
                        .toggleStyle(SwitchToggleStyle())
                        .labelsHidden()
                        .onChange(of: basicDebugEnabled) { _, newVal in
                            // When basic debug is turned off, always also turn off advanced mode.
                            if !newVal && globalStore.global.isAdvancedDebugEnabled {
                                globalStore.updateDebugState(false)
                            }
                        }
                }
                Text("🟢Enable basic debugging features. Turn this on to access Advanced Debugging options below.")
                    .font(Theme.Typography.sectionBody)
                    .foregroundColor(.gray)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 500, alignment: .leading)
            }

            // Advanced section appears only when basic toggle is on
            if basicDebugEnabled || (globalStore.global.isBasicDebugEnabled ?? false) {
                Divider().padding(.vertical, 4)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center) {
                        Text("🟢Advanced Debugging Mode")
                            .font(Theme.Typography.sectionTitle)
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { globalStore.global.isAdvancedDebugEnabled },
                            set: { newValue in
                                globalStore.updateDebugState(newValue)
                            }
                        ))
                        .toggleStyle(SwitchToggleStyle())
                        // Always show this toggle as red to emphasize caution, independent of user accent color
                        .tint(.red)
                        .accentColor(.red) // Legacy modifier for older APIs
                        .labelsHidden()
                    }
                    Text("🟢By default, the Debug Tab displays only live events. Enable Advanced Debugging to retrieve a comprehensive log of all functions.")
                        .font(Theme.Typography.sectionBody)
                        .foregroundColor(.gray)
                        .frame(maxWidth: 500, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Divider()
                        .padding(.vertical, 4)

                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.yellow)
                        Text("🟢Please note that this mode should only be activated in critical situations. Due to its high system memory usage, disable it once you have acquired the necessary information.")
                            .font(Theme.Typography.sectionBody)
                            .foregroundColor(.gray)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 500, alignment: .leading)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.default, value: basicDebugEnabled)
        .padding(16)
        .hairlineBorder()
        .padding(.horizontal, 16)
        .onAppear {
            basicDebugEnabled = globalStore.global.isBasicDebugEnabled ?? false
            if !(globalStore.global.isBasicDebugEnabled ?? false) && globalStore.global.isAdvancedDebugEnabled {
                globalStore.updateDebugState(false)
            }
        }
    }
}
