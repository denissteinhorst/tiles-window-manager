import SwiftUI
import Combine

struct DebugView: View {
    @StateObject private var debugStore = DebugStore.shared
    @StateObject private var globalStore = GlobalStore.shared
    @State private var autoScroll = true
    @State private var selectedSource: String = "All Messages"
    @State private var cursorPosition = CursorPosition(x: 0, y: 0)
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
        }
        .onAppear {
            if debugStore.messages.isEmpty && globalStore.global.isDebug {
                debugStore.addMessage(
                    source: "DebugView",
                    message: "Debug console initialized",
                    group: "Informal"
                )
            }
        }
        .onReceive(timer) { _ in
            cursorPosition = EventTapManager.shared.getCurrentCursorPosition()
        }
    }
}
