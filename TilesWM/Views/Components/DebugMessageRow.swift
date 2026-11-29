// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

struct DebugMessageRow: View {
    let message: DebugMessage
    let colorStore: ColorStore
    @State private var showCopyFeedback = false

    // Adjusted fixed widths for better alignment
    private let dateColumnWidth: CGFloat = 150
    private let sourceColumnWidth: CGFloat = 220
    private let columnSpacing: CGFloat = 8

    private var isSessionBoundary: Bool {
        message.group == "Session"
    }

    private var isErrorMessage: Bool {
        message.group == "Error"
    }

    var body: some View {
        HStack(alignment: .top, spacing: columnSpacing) {
            // Date column with fixed width
            Text(formattedDate(message.date))
                .foregroundColor(.secondary)
                .font(.system(size: 11, weight: .medium))
                .frame(width: dateColumnWidth, alignment: .leading)
                .lineLimit(1)

            // Source column with fixed width
            Text("[\(message.source) : \(message.group)]")
                .foregroundColor(getSourceColor())
                .font(.system(size: 11, weight: .bold))
                .frame(width: sourceColumnWidth, alignment: .leading)
                .lineLimit(1)

            // Message column - allows wrapping and expands to fill space
            Text(message.message)
                .foregroundColor(getMessageColor())
                .font(.system(size: 11, weight: isSessionBoundary || isErrorMessage ? .bold : .regular))
                .fixedSize(horizontal: false, vertical: true)
                .lineLimit(nil)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Copy feedback
            if showCopyFeedback {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                    .font(.system(size: 10))
                    .frame(width: 16)
                    .transition(.opacity)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            copyToClipboard("\(message.message)")
        }
        .help(LocalizationService.shared.string("debug.click_to_copy"))
        .onHover { isHovered in
            if isHovered {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
    }

    private func getSourceColor() -> Color {
        if isSessionBoundary {
            return .red
        } else if isErrorMessage {
            return .red
        } else {
            return colorStore.colorForSource(message.source)
        }
    }

    private func getMessageColor() -> Color {
        if isSessionBoundary {
            return .red
        } else if isErrorMessage {
            return .red
        } else {
            return .primary
        }
    }

    private func copyToClipboard(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)

        withAnimation {
            showCopyFeedback = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            withAnimation {
                showCopyFeedback = false
            }
        }
    }

    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter.string(from: date)
    }
}
