import SwiftUI
import UniformTypeIdentifiers

struct BackupView: View {
    @ObservedObject var profileController: ProfileListViewController
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                // Backup Section
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("🟢Backup")
                                .font(.headline)
                            Spacer()
                            Button("🟢Export Backup...") {
                                BackupService.shared.backup(profiles: profileController.profiles) { success, message in
                                    alertTitle = success ? "🟢Backup Exported" : "🟢Export Failed"
                                    alertMessage = message
                                    showAlert = true
                                }
                            }
                            .onHoverShowPointer()
                        }
                        Text("🟢Lorem ipsum dolor sit amet, consectetur adipiscing elit")
                            .font(.footnote)
                            .foregroundColor(.gray)
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.3)))
                .padding(.horizontal, 16)

                // Restore Section
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("🟢Restore")
                                .font(.headline)
                            Spacer()
                            Button("🟢Import Backup...") {
                                handleRestore()
                            }
                            .onHoverShowPointer()
                        }
                        Text("🟢Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua")
                            .font(.footnote)
                            .foregroundColor(.gray)
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.3)))
                .padding(.horizontal, 16)

                // JSON Section (Full Backup Payload Preview: profiles + settings)
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading) {
                        Text("🟢Backup JSON")
                            .font(.headline)
                        Text("🟢Raw backup payload (profiles + settings) in formatted JSON")
                            .font(.footnote)
                            .foregroundColor(.gray)
                        if let prettyJSON = buildBackupPreviewJSON() {
                            ScrollView {
                                JSONSyntaxHighlightedText(jsonString: prettyJSON)
                                    .font(.system(size: 11, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(6)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 250)
                            .background(Color(NSColor.textBackgroundColor))
                            .cornerRadius(4)
                            .padding(.top, 8)
                        } else {
                            Text("🟢No backup data available")
                                .foregroundColor(.secondary)
                                .padding(.top, 8)
                        }
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.3)))
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 16)
        }
        .alert(alertTitle, isPresented: $showAlert) {
            Button("🟢OK", role: .cancel) { }
        } message: {
            Text(alertMessage)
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
                alertTitle = "🟢Import Successful"
                alertMessage = "🟢Backup restored successfully (profiles + settings)."
            case .failure(let error):
                alertTitle = "🟢Import Failed"
                alertMessage = error.localizedDescription
            }
            showAlert = true
        }
    }

    // Helper function if not already defined
    private func prettyPrintJSON(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let prettyData = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
              let prettyPrinted = String(data: prettyData, encoding: .utf8) else {
            return nil
        }
        return prettyPrinted
    }

    // Build preview JSON using the actual BackupPayload encoder for exact fidelity
    private func buildBackupPreviewJSON() -> String? {
        let payload = BackupService.shared.makePayload(profiles: profileController.profiles)
        guard let data = try? BackupService.shared.encoder().encode(payload) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
