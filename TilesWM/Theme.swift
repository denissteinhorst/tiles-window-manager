// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

struct Theme {
    static func textColor(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .white : .black
    }

    static func accentColor(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .accentColor : .accentColor
    }

    static let dangerColor = Color(red: 0.92, green: 0.26, blue: 0.21)  // A strong red color

    struct Padding {
        static let horizontal: CGFloat = 6
        static let vertical: CGFloat = 6
        static let iconSpacing: CGFloat = 8
    }

    struct Sizes {
        static let rowHeight: CGFloat = 18
        static let titleFontSize: CGFloat = 15
        static let cornerRadius: CGFloat = 6
    }

    struct Styles {
        static func menuRowStyle<V: View>(_ content: V) -> some View {
            content
                .frame(height: Sizes.rowHeight)
                .padding(.vertical, Padding.vertical)
                .padding(.horizontal, Padding.horizontal)
        }

        static func hoverBackground(_ isHovered: Bool) -> some View {
            RoundedRectangle(cornerRadius: Sizes.cornerRadius)
                .fill(Color.accentColor)
                .opacity(isHovered ? 1 : 0)
                .padding(.vertical, 3)
        }
    }

    struct Typography {
        static let sectionTitle: Font = .system(size: 13, weight: .regular)
        static let sectionBody: Font = .system(size: 12.5, weight: .regular)
    }

    struct Window {
        static let settings = WindowConfig(
            width: 800,
            height: 800,
            title: LocalizationService.shared.string("window.settings"),
            identifier: NSUserInterfaceItemIdentifier("TilesWMSettingsWindow")
        )

        static let about = WindowConfig(
            width: 320,
            height: 320,
            title: LocalizationService.shared.string("window.about"),
            identifier: NSUserInterfaceItemIdentifier("TilesWMAboutWindow")
        )

        static let onboarding = WindowConfig(
            width: 920,
            height: 580,
            title: LocalizationService.shared.string("window.onboarding"),
            identifier: NSUserInterfaceItemIdentifier("TilesWMOnboardingWindow")
        )
    }
}

struct WindowConfig {
    let width: CGFloat
    let height: CGFloat
    let title: String
    let identifier: NSUserInterfaceItemIdentifier
}

// View modifier for consistent menu row styling
struct MenuRowModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(height: Theme.Sizes.rowHeight)
            .padding(.vertical, Theme.Padding.vertical)
            .padding(.horizontal, Theme.Padding.horizontal)
    }
}

extension View {
    func menuRowStyle() -> some View {
        modifier(MenuRowModifier())
    }
}

extension View {
    func onHoverShowPointer() -> some View {
        self.onHover { isHovered in
            if isHovered {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
    }
}
