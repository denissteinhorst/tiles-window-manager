import SwiftUI
import Combine

struct SettingsTabView: View {
    @Binding var selectedTab: SettingsTab
    @ObservedObject private var colorStore = ColorStore.shared
    @ObservedObject private var globalStore = GlobalStore.shared
    @State private var isAppActive: Bool = NSApplication.shared.isActive

    var body: some View {
        HStack(spacing: 0) {
            TabButton(tab: .general, selectedTab: $selectedTab, isAppActive: isAppActive)
            TabButton(tab: .profiles, selectedTab: $selectedTab, isAppActive: isAppActive)
            TabButton(tab: .backup, selectedTab: $selectedTab, isAppActive: isAppActive)
            if globalStore.global.isBasicDebugEnabled ?? false {
                TabButton(tab: .debug, selectedTab: $selectedTab, isAppActive: isAppActive)
            }
        }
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
    @ObservedObject private var colorStore = ColorStore.shared
    let isAppActive: Bool

    var body: some View {
        Text(tab.title)
            .onTapGesture {
                selectedTab = tab
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                ZStack {
                    if selectedTab == tab {
                        RoundedRectangle(cornerRadius: 0)
                            // Use accent only when focused; otherwise a subtle neutral fill
                            .fill((isAppActive ? colorStore.accentColor.opacity(0.2) : Color.gray.opacity(0.08)))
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
                            .fill(isAppActive ? colorStore.accentColor : Color.secondary.opacity(0.6))
                            .frame(height: 2)
                    }
                }, alignment: .bottom
            )
            .onHoverShowPointer()
    }
}
