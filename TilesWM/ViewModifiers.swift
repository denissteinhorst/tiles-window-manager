// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

struct MenuRowStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let isHovered: Bool

    func body(content: Content) -> some View {
        content
            .frame(height: Theme.Sizes.rowHeight)
            .padding(.vertical, Theme.Padding.vertical)
            .padding(.horizontal, Theme.Padding.horizontal)
            .background(isHovered ? RoundedRectangle(cornerRadius: Theme.Sizes.cornerRadius).fill(Color.accentColor) : nil)
            .foregroundColor(isHovered ? .white : Theme.textColor(for: colorScheme))
    }
}

extension View {
    func menuRowStyle(isHovered: Bool = false) -> some View {
        modifier(MenuRowStyle(isHovered: isHovered))
    }
}

    // MARK: - Pointer cursor on hover for macOS controls
    struct PointerOnHover: ViewModifier {
        @State private var hovering = false

        func body(content: Content) -> some View {
            content
                .onHover { isInside in
                    if isInside {
                        hovering = true
                        NSCursor.pointingHand.push()
                    } else {
                        hovering = false
                        NSCursor.pop()
                    }
                }
                .onDisappear {
                    // Ensure cursor stack is balanced if view disappears while hovering
                    if hovering {
                        hovering = false
                        NSCursor.pop()
                    }
                }
        }
    }

    extension View {
        /// Changes the cursor to a pointing hand while hovering this view (macOS only).
        func pointerOnHover() -> some View { modifier(PointerOnHover()) }
    }

    // MARK: - I-beam cursor on hover (for text-like areas)
    struct IBeamOnHover: ViewModifier {
        @State private var hovering = false

        func body(content: Content) -> some View {
            content
                .onHover { isInside in
                    if isInside {
                        hovering = true
                        NSCursor.iBeam.push()
                    } else {
                        hovering = false
                        NSCursor.pop()
                    }
                }
                .onDisappear {
                    if hovering {
                        hovering = false
                        NSCursor.pop()
                    }
                }
        }
    }

    extension View {
        /// Changes the cursor to an I-beam while hovering this view (macOS only).
        func iBeamOnHover() -> some View { modifier(IBeamOnHover()) }

        /// Convenience: apply pointer hand only when enabled
        @ViewBuilder
        func pointerOnHover(enabled: Bool) -> some View {
            if enabled { self.pointerOnHover() } else { self }
        }
    }
