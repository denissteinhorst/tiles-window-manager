import SwiftUI

struct SettingsDebugSection: View {
    @ObservedObject private var globalStore: GlobalStore
    // Observe color store so toggle reflects live accent changes (including system accent)
    @ObservedObject private var colorStore = ColorStore.shared

    init(globalStore: GlobalStore) {
        self.globalStore = globalStore
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading) {
                HStack {
                    Text("🟢Advanced Debugging-Mode")
                        .font(.headline)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { globalStore.global.isDebug },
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
                    .font(.footnote)
                    .foregroundColor(.gray)
                    .frame(maxWidth: 500, alignment: .leading)

                .padding(.bottom, 10)
                Divider()
                .padding(.bottom, 10)

                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.yellow)
                    Text("🟢Please note that this mode should only be activated in critical situations. Due to its high system memory usage, disable it once you have acquired the necessary information.")
                        .font(.footnote)
                        .foregroundColor(.gray)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 500, alignment: .leading)
                }
            }
        }
        .padding(16)
        .hairlineBorder()
        .padding(.horizontal, 16)
    }
}
