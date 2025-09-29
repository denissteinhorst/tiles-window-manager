import SwiftUI

struct SettingsTabView: View {
    @Binding var selectedTab: SettingsTab
    @ObservedObject private var colorStore = ColorStore.shared
    @ObservedObject private var globalStore = GlobalStore.shared

    var body: some View {
        HStack(spacing: 0) {
            TabButton(tab: .general, selectedTab: $selectedTab)
            TabButton(tab: .profiles, selectedTab: $selectedTab)
            TabButton(tab: .backup, selectedTab: $selectedTab)
            if globalStore.global.isBasicDebugEnabled ?? false {
                TabButton(tab: .debug, selectedTab: $selectedTab)
            }
        }
        .cornerRadius(4)
    }
}

private struct TabButton: View {
    let tab: SettingsTab
    @Binding var selectedTab: SettingsTab
    @ObservedObject private var colorStore = ColorStore.shared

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
                            .fill(colorStore.accentColor.opacity(0.2))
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
                            .fill(colorStore.accentColor)
                            .frame(height: 2)
                    }
                }, alignment: .bottom
            )
            .onHoverShowPointer()
    }
}
