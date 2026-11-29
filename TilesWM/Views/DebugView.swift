// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import Combine
import UniformTypeIdentifiers

struct DebugView: View {
    @StateObject private var debugStore = DebugStore.shared
    @StateObject private var globalStore = GlobalStore.shared
    @State private var autoScroll = true
    @State private var selectedSource: String = DebugStore.allMessagesSourceTag
    @State private var cursorPosition = CursorPosition(x: 0, y: 0)
    @State private var showCopyConsoleFeedback = false
    @State private var isVisible = false
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            DebugViewGlobalsObserver(cursorPosition: $cursorPosition)

            Divider()

            // Controls
            HStack(spacing: 16) {
                Toggle(LocalizationService.shared.string("debug.auto_scroll"), isOn: $autoScroll)
                    .controlSize(.small)

                Divider()
                    .frame(height: 16)

                Picker(LocalizationService.shared.string("debug.filter"), selection: $selectedSource) {
                    ForEach(debugStore.messageSources, id: \.self) { source in
                        Text(source == DebugStore.allMessagesSourceTag ? DebugStore.allMessagesSourceDisplay : source)
                            .tag(source)
                    }
                }
                .labelsHidden()
                .frame(width: 180)
                .help(LocalizationService.shared.string("debug.filter_help"))

                Spacer()

                Button(LocalizationService.shared.string("debug.insert_linebreak")) {
                    debugStore.addMessage(
                        source: "DebugView",
                        message: "----------------------------------------------------------------------",
                        group: "Error"
                    )
                }
                .controlSize(.small)

                Button(LocalizationService.shared.string("debug.clear_console")) {
                    debugStore.clearAllMessages()
                    debugStore.addMessage(
                      source: "DebugView",
                      message: "Cleared all debug messages at: \"\(Date())\"",
                      group: "Informal"
                    )
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            DebugViewConsole(
                autoScroll: $autoScroll,
                selectedSource: $selectedSource
            )

            // Bottom action bar
            Divider()

            HStack(spacing: 12) {

                 Button(LocalizationService.shared.string("debug.feedback_hub")) {
                    openFeedbackURL("https://github.com/denissteinhorst/tiles-window-manager/issues", label: "Feedback Hub")
                }
                .controlSize(.small)
                .help(LocalizationService.shared.string("debug.feedback_hub_help"))

                Divider()
                    .frame(height: 16)

                Button(LocalizationService.shared.string("debug.report_bug")) {
                    openFeedbackURL("https://github.com/denissteinhorst/tiles-window-manager/issues/new?template=bug_report.md", label: "Bug report")
                }
                .controlSize(.small)
                .help(LocalizationService.shared.string("debug.report_bug_help"))

                Button(LocalizationService.shared.string("debug.request_feature")) {
                    openFeedbackURL("https://github.com/denissteinhorst/tiles-window-manager/issues/new?template=feature_request.md", label: "Feature request")
                }
                .controlSize(.small)
                .help(LocalizationService.shared.string("debug.request_feature_help"))

                Button(LocalizationService.shared.string("debug.ask_question")) {
                    openFeedbackURL("https://github.com/denissteinhorst/tiles-window-manager/issues/new?template=ask-a-question.md", label: "Question")
                }
                .controlSize(.small)
                .help(LocalizationService.shared.string("debug.ask_question_help"))

                Spacer()

                Button(LocalizationService.shared.string("debug.copy_console")) {
                    let text = consoleTextToCopy()
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)

                    withAnimation {
                        showCopyConsoleFeedback = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                        withAnimation {
                            showCopyConsoleFeedback = false
                        }
                    }
                }
                .help(LocalizationService.shared.string("debug.copy_console_help"))
                .controlSize(.small)
                .overlay(alignment: .trailing) {
                    if showCopyConsoleFeedback {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.system(size: 12))
                            .transition(.opacity)
                            .offset(x: 16)
                    }
                }

                Button(LocalizationService.shared.string("debug.export_log")) {
                    exportLog()
                }
                .help(LocalizationService.shared.string("debug.export_log_help"))
                .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()
        }
        .onAppear {
            isVisible = true
            if globalStore.global.isAdvancedDebugEnabled {
                debugStore.startLiveReader()
            }
            if debugStore.messages.isEmpty && globalStore.global.isAdvancedDebugEnabled {
                debugStore.addMessage(
                    source: "DebugView",
                    message: "Debug console initialized",
                    group: "Informal"
                )
            }
        }
        .onDisappear {
            isVisible = false
            debugStore.stopLiveReader()
        }
        .onChange(of: globalStore.global.isAdvancedDebugEnabled) { _, newValue in
            if newValue {
                if isVisible { debugStore.startLiveReader() }
            } else {
                debugStore.stopLiveReader()
            }
        }
        .onReceive(debugStore.$messageSources) { sources in
            guard !sources.contains(selectedSource) else { return }
            selectedSource = sources.first ?? DebugStore.allMessagesSourceTag
        }
        .onReceive(timer) { _ in
            cursorPosition = EventTapManager.shared.getCurrentCursorPosition()
        }
    }

    // MARK: - Helpers
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter
    }()

    private static let filenameDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    private func formattedDate(_ date: Date) -> String {
        Self.dateFormatter.string(from: date)
    }

    private func consoleTextToCopy() -> String {
        // If debugging is disabled, reflect that in the copied text
        guard globalStore.global.isAdvancedDebugEnabled else {
            return "Debugging is disabled. Enable it in settings to capture messages."
        }

        let messagesToCopy: [DebugMessage]
        if selectedSource == DebugStore.allMessagesSourceTag {
            messagesToCopy = debugStore.messages
        } else {
            messagesToCopy = debugStore.messages.filter { $0.source == selectedSource }
        }

        // Format similar to the console rows
        return messagesToCopy.map { msg in
            "\(formattedDate(msg.date)) [\(msg.source) : \(msg.group)] \(msg.message)"
        }.joined(separator: "\n")
    }

    private func exportLog() {
        guard globalStore.global.isAdvancedDebugEnabled else {
            debugStore.addMessage(
                source: "DebugView",
                message: "Export skipped: advanced debug is disabled",
                group: "Error"
            )
            return
        }

        let messages = debugStore.exportableMessages()
        guard !messages.isEmpty else {
            debugStore.addMessage(
                source: "DebugView",
                message: "Export skipped: no debug messages recorded for this run",
                group: "Informal"
            )
            return
        }

        let logText = makeExportFileText(from: messages)
        let defaultFilename = "TilesWM-DebugLog-\(Self.filenameDateFormatter.string(from: Date())).log"

        showSaveFileDialog(
            defaultFilename: defaultFilename,
            allowedTypes: [.plainText]
        ) { url in
            guard let url = url else {
                debugStore.addMessage(
                    source: "DebugView",
                    message: "Export cancelled by user",
                    group: "Informal"
                )
                return
            }

            do {
                try logText.write(to: url, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([
                    .posixPermissions: NSNumber(value: 0o600)
                ], ofItemAtPath: url.path)
                debugStore.addMessage(
                    source: "DebugView",
                    message: "Exported debug log to \(url.lastPathComponent)",
                    group: "Informal"
                )
            } catch {
                debugStore.addMessage(
                    source: "DebugView",
                    message: "Failed to export debug log: \(error.localizedDescription)",
                    group: "Error"
                )
            }
        }
    }

    private func makeExportFileText(from messages: [DebugMessage]) -> String {
        var lines: [String] = []
        lines.append("TilesWM Debug Log Export")
        lines.append("Exported at: \(formattedDate(Date()))")
        lines.append("Sessions in file: \(Set(messages.map { $0.session }).count)")
        lines.append("Note: Logs include entries from the beginning of this application run.")
        lines.append("")

        for message in messages {
            lines.append("\(formattedDate(message.date)) [\(message.source) : \(message.group)] \(message.message)")
        }

        return lines.joined(separator: "\n")
    }

    private func openFeedbackURL(_ urlString: String, label: String) {
        guard let url = URL(string: urlString) else {
            debugStore.addMessage(
                source: "DebugView",
                message: "Failed to create URL for \(label)",
                group: "Error"
            )
            return
        }

        NSWorkspace.shared.open(url)
        debugStore.addMessage(
            source: "DebugView",
            message: "Opened \(label) feedback URL: \(url.absoluteString)",
            group: "Informal"
        )
    }
}
