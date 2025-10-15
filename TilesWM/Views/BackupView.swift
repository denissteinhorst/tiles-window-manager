import SwiftUI
import UniformTypeIdentifiers

struct BackupView: View {
    @ObservedObject var profileController: ProfileListViewController
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    @State private var nonJsonHeight: CGFloat = 0
    @State private var previewJSON: String? = nil
    @State private var isLoadingPreview: Bool = false

    private struct CombinedHeightKey: PreferenceKey {
        static var defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
    }

    var body: some View {
        GeometryReader { geometry in
            let verticalPadding: CGFloat = 32 // matches outer .padding(.vertical, 16)
            let interSectionSpacing: CGFloat = 16
            let computedHeight = geometry.size.height - nonJsonHeight - interSectionSpacing - verticalPadding
            let jsonHeight = nonJsonHeight == 0 ? 150 : max(computedHeight, 200)

            VStack(spacing: 16) {
                // Group the top section and measure combined height once
                VStack(alignment: .leading, spacing: 4) {
                    Text("🟢Backup and Restore")
                        .font(.system(size: 13, weight: .semibold))
                    backupAndRestoreSection
                }
                .padding(.horizontal, 16)
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: CombinedHeightKey.self, value: proxy.size.height)
                })

                jsonSection(height: jsonHeight)
            }
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .top)
            .onPreferenceChange(CombinedHeightKey.self) { h in
                // Update only if meaningfully changed to reduce frame churn
                if abs(h - nonJsonHeight) > 2 { nonJsonHeight = h }
            }
        }
        .onAppear { updatePreviewJSON() }
        .alert(alertTitle, isPresented: $showAlert) {
            Button("🟢OK", role: .cancel) { }
        } message: {
            Text(alertMessage)
        }
    }

    // MARK: - Section Builders
    private var backupAndRestoreSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                // Export row
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("🟢Export Profiles & Settings")
                            .font(Theme.Typography.sectionTitle)
                        Spacer()
                        Button("🟢Export Backup...") {
                            BackupService.shared.backup(profiles: profileController.profiles) { success, message in
                                alertTitle = success ? "🟢Backup Exported" : "🟢Export Failed"
                                alertMessage = message
                                showAlert = true
                                if success { updatePreviewJSON() }
                            }
                        }
                        .onHoverShowPointer()
                    }
                    Text("🟢Create a JSON backup of all profiles and application settings. Keep this file in a safe place.")
                        .font(Theme.Typography.sectionBody)
                        .foregroundColor(.gray)
                        .frame(maxWidth: 500, alignment: .leading)
                        .padding(.top, -1)
                }

                Divider()
                    .padding(.vertical, 4)

                // Import row
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("🟢Import Backup")
                            .font(Theme.Typography.sectionTitle)
                        Spacer()
                        Button("🟢Import Backup...") { handleRestore() }
                            .onHoverShowPointer()
                    }
                    Text("🟢Restore your profiles and settings from a previously exported backup file (e.g., tileswm-backup-YYYY-MM-DD-HH-mm-ss.json).")
                        .font(Theme.Typography.sectionBody)
                        .foregroundColor(.gray)
                        .frame(maxWidth: 500, alignment: .leading)
                        .padding(.top, -1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
        .frame(maxWidth: .infinity)
        // Outer wrapper already applies horizontal padding for alignment
    }

    // Removed old individual backupSection/restoreSection in favor of combined backupAndRestoreSection

    private func jsonSection(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("🟢Backup Preview")
                .font(.system(size: 13, weight: .semibold))

            GroupBox {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("🟢Raw JSON")
                            .font(Theme.Typography.sectionTitle)
                        Spacer()
                    }
                    Text("🟢Raw backup payload (profiles + settings) in formatted JSON")
                        .font(Theme.Typography.sectionBody)
                        .foregroundColor(.gray)
                        .frame(maxWidth: 500, alignment: .leading)
                        .padding(.top, 2)

                    Group {
                        if isLoadingPreview {
                            ProgressView().controlSize(.small)
                                .padding(.top, 2)
                        } else if let prettyJSON = previewJSON {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(prettyJSON)
                                        .font(.system(size: 11, design: .monospaced))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal, 10)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: height)
                            .animation(.none, value: height)
                        } else {
                            Text("🟢No backup data available")
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.top, 8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
    }

    private func handleRestore() {
        BackupService.shared.restore { result in
            switch result {
            case .success:
                alertTitle = "🟢Import Successful"
                alertMessage = "🟢Backup restored successfully (profiles + settings)."
                updatePreviewJSON()
            case .failure(let error):
                alertTitle = "🟢Import Failed"
                alertMessage = error.localizedDescription
            }
            showAlert = true
        }
    }

    // Build preview JSON asynchronously to keep the UI responsive
    private func updatePreviewJSON() {
        isLoadingPreview = true
        previewJSON = nil
        DispatchQueue.global(qos: .userInitiated).async {
            guard let payload = BackupService.shared.latestPayloadFromDatabase(),
                  let data = try? BackupService.shared.encoder().encode(payload),
                  let string = String(data: data, encoding: .utf8) else {
                DispatchQueue.main.async {
                    self.previewJSON = nil
                    self.isLoadingPreview = false
                }
                return
            }
            DispatchQueue.main.async {
                self.previewJSON = BackupService.shared.formatJSONString(string)
                self.isLoadingPreview = false
            }
        }
    }
}
