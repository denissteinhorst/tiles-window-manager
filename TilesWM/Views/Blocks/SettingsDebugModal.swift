// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import Combine

struct SettingsDebugModal: View {
    @ObservedObject private var globalStore: GlobalStore
    @ObservedObject private var debugStore: DebugStore
    @Binding var showModal: Bool
    @State private var countdownSeconds: Int
    @State private var countdownTimer: AnyCancellable?

    init(globalStore: GlobalStore, showModal: Binding<Bool>, initialCountdown: Int = 20) {
        self.globalStore = globalStore
        self.debugStore = DebugStore.shared
        self._showModal = showModal
        self._countdownSeconds = State(initialValue: initialCountdown)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .edgesIgnoringSafeArea(.all)

            VStack(spacing: 20) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 40))
                    .foregroundColor(ColorStore.shared.accentColor)

                Text(LocalizationService.shared.string("settings.debug_modal.title"))
                    .font(.headline)

                Text(LocalizationService.shared.string("settings.debug_modal.message"))
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 20)

                VStack(spacing: 6) {
                    // Restart button
                    Button {
                        debugStore.addMessage(
                            source: "SettingsDebugModal",
                            message: "Application restart triggered manually",
                            group: "System"
                        )
                        countdownTimer?.cancel()
                        restartApplication()
                    } label: {
                        Text(LocalizationService.shared.string("settings.debug_modal.restart_now"))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ColorStore.shared.accentColor)
                    .controlSize(.large)
                    .keyboardShortcut(.return, modifiers: [])

                    // Continue button
                    Button {
                        debugStore.addMessage(
                            source: "SettingsDebugModal",
                            message: "Debug mode activated without restart",
                            group: "System"
                        )
                        showModal = false
                        countdownTimer?.cancel()
                    } label: {
                        Text(LocalizationService.shared.string("settings.debug_modal.continue"))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    Spacer()
                        .frame(height: 6)

                    // Cancel button
                    Button {
                        globalStore.updateDebugState(false)
                        showModal = false
                        countdownTimer?.cancel()
                        debugStore.addMessage(
                            source: "SettingsDebugModal",
                            message: "Debug mode activation cancelled by user",
                            group: "Informal"
                        )
                    } label: {
                        Text(LocalizationService.shared.string("common.buttons.cancel"))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .keyboardShortcut(.escape, modifiers: [])
                }
                .frame(width: 250)

                Divider()

                HStack(spacing: 0) {
                    Text(LocalizationService.shared.string("settings.debug_modal.countdown_prefix"))
                    Text("\(countdownSeconds)")
                    Text(LocalizationService.shared.string("settings.debug_modal.countdown_suffix"))
                }
                .foregroundColor(.secondary)
                .font(.caption)
                .padding(.top, 10)
            }
            .padding(30)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(NSColor.windowBackgroundColor))
                    .shadow(color: Color.black.opacity(0.2), radius: 10)
            )
            .frame(width: 400)
        }
        .onAppear(perform: startCountdown)
        .onDisappear {
            countdownTimer?.cancel()
        }
    }

    private func startCountdown() {
        countdownTimer = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { _ in
                if countdownSeconds > 1 {
                    countdownSeconds -= 1
                } else {
                    countdownTimer?.cancel()
                    if showModal {
                        restartApplication()
                    }
                }
            }
    }
}
