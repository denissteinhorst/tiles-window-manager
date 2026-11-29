// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit
import Combine

struct SelectBoxStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    private var hoverBackgroundColor: Color {
        colorScheme == .dark ?
            Color(red: 162/255, green: 162/255, blue: 165/255).opacity(0.7) :
            Color(white: 1.0)
    }

    private var buttonBackgroundColor: Color {
        colorScheme == .dark ?
            Color(red: 70/255, green: 70/255, blue: 70/255) :  // #464646
            Color(red: 232/255, green: 232/255, blue: 232/255) // #E8E8E8
    }

    private var borderColor: Color {
        colorScheme == .dark ?
            Color.black.opacity(0.6) :
            Color.gray.opacity(0.3)
    }

    func body(content: Content) -> some View {
        content
            .pickerStyle(.menu)
            .menuStyle(
                BorderlessButtonMenuStyle(
                    backgroundColor: buttonBackgroundColor,
                    borderColor: borderColor,
                    borderWidth: 0.5
                )
            )
            // Don't apply a global primary color here; the picker label and
            // the menu items need explicit colors so they render correctly
            // in both light and dark mode.
            .buttonStyle(.borderless)
            .padding(.vertical, 4)
            .padding(.leading, 6)
            .padding(.trailing, -2)
            .background(isHovered ? hoverBackgroundColor : Color.clear)
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isHovered ? borderColor : Color.clear, lineWidth: 0.5)
            )
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

// Add a custom BorderlessButtonMenuStyle
struct BorderlessButtonMenuStyle: MenuStyle {
    let backgroundColor: Color
    let borderColor: Color
    let borderWidth: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        Menu(configuration)
            .background(backgroundColor)
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(borderColor, lineWidth: borderWidth)
            )
    }
}

struct selectBox<T: Identifiable & CustomStringConvertible & Hashable>: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var colorStore = ColorStore.shared
    let title: String
    let items: [T]
    let selectedItem: T
    let onSelect: (T) -> Void
    @State private var isAppActive: Bool = NSApplication.shared.isActive

    // Use explicit static colors to avoid being affected by accent/tint.
    // Light mode: off-black. Dark mode: off-white.
    private var staticLabelColor: Color {
        if colorScheme == .dark {
            return Color(red: 245/255, green: 245/255, blue: 247/255) // off-white
        } else {
            return Color(red: 20/255, green: 20/255, blue: 20/255) // off-black
        }
    }

    /// Creates Text with muted dash formatting for language names
    private func mutedDashText(_ text: String, isActive: Bool) -> Text {
        if let dashRange = text.range(of: " - ") {
            let firstPart = String(text[..<dashRange.lowerBound])
            let dashAndRest = String(text[dashRange.lowerBound...])

            return Text(firstPart)
                .foregroundColor(isActive ? staticLabelColor : staticLabelColor.opacity(0.65)) +
                   Text(dashAndRest)
                .foregroundColor(isActive ? staticLabelColor.opacity(0.5) : staticLabelColor.opacity(0.4))
        } else {
            return Text(text)
                .foregroundColor(isActive ? staticLabelColor : staticLabelColor.opacity(0.65))
        }
    }

    var body: some View {
        Picker(title, selection: Binding(
            get: { selectedItem },
            set: { onSelect($0) }
        )) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                // Use mutedDashText to render language names with muted second part
                mutedDashText(item.description, isActive: isAppActive)
                    .tag(item)
                // Add divider after "Always Active-Mode" (first item) for UtilityKey types
                if index == 0 && item is UtilityKey {
                    Divider()
                }
            }
        }
        .labelsHidden()
        .modifier(SelectBoxStyle())
        // Use the same static label color for the closed label, dimmed when inactive.
        .foregroundColor(isAppActive ? staticLabelColor : staticLabelColor.opacity(0.65))
        // Ensure the chevrons/dropdown indicators lose accent when window is not focused
        .tint(isAppActive ? colorStore.accentColor : staticLabelColor.opacity(0.5))
        .accentColor(isAppActive ? colorStore.accentColor : staticLabelColor.opacity(0.5))
        .frame(maxWidth: .infinity, alignment: .trailing)
        // Refresh/dim when app focus changes so the control loses accent when unfocused
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isAppActive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            isAppActive = false
        }
    }
}
