// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

struct DebugViewConsole: View {
    @StateObject private var debugStore = DebugStore.shared
    @StateObject private var globalStore = GlobalStore.shared
    @StateObject private var colorStore = ColorStore.shared
    @Binding var autoScroll: Bool
    @Binding var selectedSource: String

    private var filteredMessages: [DebugMessage] {
        // Don't show live messages when debugging is disabled
    guard globalStore.global.isAdvancedDebugEnabled else { return [] }

        if selectedSource == DebugStore.allMessagesSourceTag {
            return debugStore.messages
        }
        return debugStore.messages.filter { $0.source == selectedSource }
    }

    var body: some View {
        ScrollView {
            ScrollViewReader { proxy in
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !globalStore.global.isAdvancedDebugEnabled {
                        DisabledDebugMessage()
                    } else {
                        // Only render and observe message changes when debugging is enabled
                        ForEach(filteredMessages) { message in
                            DebugMessageRow(
                                message: message,
                                colorStore: colorStore
                            )
                            .id(message.id)
                            Divider()
                                .opacity(0.3)
                        }
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .onChange(of: autoScroll) { _, isEnabled in
                    if isEnabled && globalStore.global.isAdvancedDebugEnabled, let lastId = debugStore.messages.last?.id {
                        withAnimation {
                            proxy.scrollTo(lastId, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: debugStore.messages) { _, messages in
                    // Only react to message changes when debugging is enabled
                    if autoScroll && globalStore.global.isAdvancedDebugEnabled, let lastId = messages.last?.id {
                        withAnimation {
                            proxy.scrollTo(lastId, anchor: .bottom)
                        }
                    }
                }
                .onAppear {
                    if globalStore.global.isAdvancedDebugEnabled, let lastId = debugStore.messages.last?.id {
                        proxy.scrollTo(lastId, anchor: .bottom)
                    }
                }
            }
        }
        .background(Color(NSColor.textBackgroundColor).opacity(0.95))
        .font(.system(.body, design: .monospaced))
    }
}

private struct DisabledDebugMessage: View {
    // Use a static timestamp so it doesn't update constantly
    private static let staticTimestamp = DateFormatter.debugTimestamp.string(from: Date())

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Text(Self.staticTimestamp)
                .foregroundColor(.secondary)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 150, alignment: .leading)

            Text("[DebugView : Notice]")
                .foregroundColor(.orange)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 210, alignment: .leading)

            Text(LocalizationService.shared.string("debug.disabled_message"))
                .foregroundColor(.primary)
                .font(.system(size: 11, weight: .regular))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 500, alignment: .leading)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 10)

        Divider()
            .opacity(0.3)
    }
}

private extension DateFormatter {
    static let debugTimestamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter
    }()
}
