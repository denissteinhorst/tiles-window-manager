// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import Combine

struct SettingsTabView: View {
    @Binding var selectedTab: SettingsTab
    @ObservedObject private var colorStore = ColorStore.shared
    @ObservedObject private var globalStore = GlobalStore.shared
    @ObservedObject private var localizationService = LocalizationService.shared
    @State private var isAppActive: Bool = NSApplication.shared.isActive

    var body: some View {
        HStack(spacing: 0) {
            TabButton(tab: .general, selectedTab: $selectedTab, accentColor: colorStore.accentColor, isAppActive: isAppActive)
            TabButton(tab: .profiles, selectedTab: $selectedTab, accentColor: colorStore.accentColor, isAppActive: isAppActive)
            TabButton(tab: .backup, selectedTab: $selectedTab, accentColor: colorStore.accentColor, isAppActive: isAppActive)
            if globalStore.global.isBasicDebugEnabled ?? false {
                TabButton(tab: .debug, selectedTab: $selectedTab, accentColor: colorStore.accentColor, isAppActive: isAppActive)
            }
        }
        // Ensure selection changes do not trigger any implicit animations that could feel sluggish
        .animation(nil, value: selectedTab)
        .animation(nil, value: isAppActive)
        .cornerRadius(4)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isAppActive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            isAppActive = false
        }
    }
}

private struct TabButton: View {
    let tab: SettingsTab
    @Binding var selectedTab: SettingsTab
    let accentColor: Color
    let isAppActive: Bool
    @ObservedObject private var localizationService = LocalizationService.shared

    var body: some View {
        Button(action: {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) {
                selectedTab = tab
            }
        }) {
            Text(tab.title)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    ZStack {
                        if selectedTab == tab {
                            RoundedRectangle(cornerRadius: 0)
                                // Use accent only when focused; otherwise a subtle neutral fill
                                .fill((isAppActive ? accentColor.opacity(0.2) : Color.gray.opacity(0.08)))
                        } else {
                            RoundedRectangle(cornerRadius: 0)
                                .fill(Color.gray.opacity(0.05))
                        }
                    }
                )
                .overlay(
                    VStack {
                        Spacer()
                        if selectedTab == tab {
                            Rectangle()
                                // Use accent underline only when focused; dim when inactive
                                .fill(isAppActive ? accentColor : Color.secondary.opacity(0.6))
                                .frame(height: 2)
                        }
                    }, alignment: .bottom
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .onHoverShowPointer()
    }
}
