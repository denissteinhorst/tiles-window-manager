// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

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
                    Text(LocalizationService.shared.string("backup.title"))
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
            Button(LocalizationService.shared.string("common.buttons.ok"), role: .cancel) { }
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
                        Text(LocalizationService.shared.string("backup.export_title"))
                            .font(Theme.Typography.sectionTitle)
                        Spacer()
                        Button(LocalizationService.shared.string("backup.export_button")) {
                            BackupService.shared.backup(profiles: profileController.profiles) { success, message in
                                alertTitle = success ? LocalizationService.shared.string("backup.export_success") : LocalizationService.shared.string("backup.export_failed")
                                alertMessage = message
                                showAlert = true
                                if success { updatePreviewJSON() }
                            }
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.gray.opacity(0.15))
                        .cornerRadius(6)
                        .foregroundColor(.primary)
                        .onHoverShowPointer()
                    }
                    Text(LocalizationService.shared.string("backup.export_description"))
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
                        Text(LocalizationService.shared.string("backup.import_title"))
                            .font(Theme.Typography.sectionTitle)
                        Spacer()
                        Button(LocalizationService.shared.string("backup.import_button")) { handleRestore() }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.gray.opacity(0.15))
                            .cornerRadius(6)
                            .foregroundColor(.primary)
                            .onHoverShowPointer()
                    }
                    Text(LocalizationService.shared.string("backup.import_description"))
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
            Text(LocalizationService.shared.string("backup.preview_title"))
                .font(.system(size: 13, weight: .semibold))

            GroupBox {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(LocalizationService.shared.string("backup.raw_json"))
                            .font(Theme.Typography.sectionTitle)
                        Spacer()
                    }
                    Text(LocalizationService.shared.string("backup.raw_json_description"))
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
                            Text(LocalizationService.shared.string("backup.no_backup_data"))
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
                alertTitle = LocalizationService.shared.string("backup.import_success")
                alertMessage = LocalizationService.shared.string("backup.import_message")
                updatePreviewJSON()
            case .failure(let error):
                alertTitle = LocalizationService.shared.string("backup.import_failed")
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
