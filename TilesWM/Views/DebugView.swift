import SwiftUI
import Combine

struct DebugView: View {
    @StateObject private var debugStore = DebugStore.shared
    @StateObject private var globalStore = GlobalStore.shared
    @State private var autoScroll = true
    @State private var selectedSource: String = "All Messages"
    @State private var cursorPosition = CursorPosition(x: 0, y: 0)
    @State private var showCopyConsoleFeedback = false
    @State private var isVisible = false
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    private var availableSources: [String] {
        var sources = Set(debugStore.messages.map { $0.source })
        sources.insert("All Messages")
        return Array(sources).sorted()
    }

    var body: some View {
        VStack(spacing: 0) {
            DebugViewGlobalsObserver(cursorPosition: $cursorPosition)

            Divider()

            // Controls
            HStack(spacing: 16) {
                Toggle("🟢Auto-Scroll", isOn: $autoScroll)
                    .controlSize(.small)

                Divider()
                    .frame(height: 16)

                Picker("🟢Filter:", selection: $selectedSource) {
                    ForEach(availableSources, id: \.self) { source in
                        Text(source).tag(source)
                    }
                }
                .labelsHidden()
                .frame(width: 180)
                .help("🟢Filter messages by source")

                Spacer()

                Button("🟢Insert Linebreak") {
                    debugStore.addMessage(
                        source: "DebugView",
                        message: "----------------------------------------------------------------------",
                        group: "Error"
                    )
                }
                .controlSize(.small)

                Button("🟢Copy Console") {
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
                .help("🟢Copy all currently visible messages to clipboard")
                .controlSize(.small)

                Group {
                    if showCopyConsoleFeedback {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.system(size: 12))
                            .transition(.opacity)
                    } else {
                        Color.clear
                            .frame(width: 16, height: 16)
                    }
                }

                Button("🟢Clear Console") {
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

            HStack {
                Spacer()

                Button {
                    if let url = URL(string: "https://www.tileswm.app/bug-report") {
                        NSWorkspace.shared.open(url)
                        debugStore.addMessage(
                            source: "DebugView",
                            message: "Opened bug report URL: \(url.absoluteString)",
                            group: "Informal"
                        )
                    }
                } label: {
                    Label("🟢 Report an error with TilesWM to the Developer", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .frame(maxWidth: 560)
                }
                .buttonStyle(.borderedProminent)
                .help("🟢Open the TilesWM bug report page in your default browser")
                .accessibilityLabel("Report an error with TilesWM to the Developer")

                Spacer()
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

    private func formattedDate(_ date: Date) -> String {
        Self.dateFormatter.string(from: date)
    }

    private func consoleTextToCopy() -> String {
        // If debugging is disabled, reflect that in the copied text
        guard globalStore.global.isAdvancedDebugEnabled else {
            return "Debugging is disabled. Enable it in settings to capture messages."
        }

        let messagesToCopy: [DebugMessage]
        if selectedSource == "All Messages" {
            messagesToCopy = debugStore.messages
        } else {
            messagesToCopy = debugStore.messages.filter { $0.source == selectedSource }
        }

        // Format similar to the console rows
        return messagesToCopy.map { msg in
            "\(formattedDate(msg.date)) [\(msg.source) : \(msg.group)] \(msg.message)"
        }.joined(separator: "\n")
    }
}
