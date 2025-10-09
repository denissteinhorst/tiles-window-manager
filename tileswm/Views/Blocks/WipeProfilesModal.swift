import SwiftUI
import Combine

private struct CountdownConfirmModal: View {
    @Binding var showModal: Bool
    let iconName: String
    let iconColor: Color
    let title: String
    let message: String
    let confirmButtonTitle: String
    let confirmTint: Color
    let confirmDelay: Int
    let countdownMessage: (Int) -> String
    let readyMessage: String
    let onConfirm: () -> Void
    let onCancel: (() -> Void)?

    @State private var isConfirmEnabled = false
    @State private var countdown: Int
    @State private var countdownTimer: AnyCancellable?

    init(showModal: Binding<Bool>,
         iconName: String,
         iconColor: Color,
         title: String,
         message: String,
         confirmButtonTitle: String,
         confirmTint: Color = .red,
         confirmDelay: Int = 3,
         countdownMessage: @escaping (Int) -> String,
         readyMessage: String,
         onConfirm: @escaping () -> Void,
         onCancel: (() -> Void)? = nil) {
        _showModal = showModal
        self.iconName = iconName
        self.iconColor = iconColor
        self.title = title
        self.message = message
        self.confirmButtonTitle = confirmButtonTitle
        self.confirmTint = confirmTint
        self.confirmDelay = confirmDelay
        self.countdownMessage = countdownMessage
        self.readyMessage = readyMessage
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        _countdown = State(initialValue: max(confirmDelay, 0))
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .edgesIgnoringSafeArea(.all)

            VStack(spacing: 20) {
                Image(systemName: iconName)
                    .font(.system(size: 40))
                    .foregroundColor(iconColor)

                Text(title)
                    .font(.headline)

                Text(message)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 20)

                VStack(spacing: 6) {
                    Button {
                        confirmAction()
                    } label: {
                        Text(confirmButtonTitle)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(confirmTint)
                    .controlSize(.large)
                    .disabled(!isConfirmEnabled)

                    Button {
                        cancelAction()
                    } label: {
                        Text("🟢Cancel")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .keyboardShortcut(.escape, modifiers: [])
                }
                .frame(width: 250)

                if confirmDelay > 0 && !isConfirmEnabled {
                    Divider()
                    Text(countdownMessage(countdown))
                        .foregroundColor(.secondary)
                        .font(.caption)
                        .padding(.top, 10)
                } else if !readyMessage.isEmpty {
                    Text(readyMessage)
                        .foregroundColor(.secondary)
                        .font(.caption)
                        .padding(.top, 10)
                }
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
        countdownTimer?.cancel()
        countdown = max(confirmDelay, 0)
        if confirmDelay <= 0 {
            isConfirmEnabled = true
            return
        }
        isConfirmEnabled = false
        countdownTimer = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { _ in
                if countdown > 1 {
                    countdown -= 1
                } else {
                    countdownTimer?.cancel()
                    isConfirmEnabled = true
                }
            }
    }

    private func confirmAction() {
        guard isConfirmEnabled else { return }
        countdownTimer?.cancel()
        showModal = false
        onConfirm()
    }

    private func cancelAction() {
        countdownTimer?.cancel()
        showModal = false
        onCancel?()
    }
}

struct WipeProfilesModal: View {
    @Binding var showModal: Bool
    let onConfirm: () -> Void

    var body: some View {
        CountdownConfirmModal(
            showModal: $showModal,
            iconName: "exclamationmark.triangle",
            iconColor: .red,
            title: "🟢Reset All Profile Data",
            message: "🟢This action will permanently delete all your profile data. This cannot be undone!",
            confirmButtonTitle: "🟢Yes, reset everything",
            confirmTint: .red,
            confirmDelay: 3,
            countdownMessage: { countdown in
                "🟢Confirm button will be enabled in \(countdown) 🟢seconds"
            },
            readyMessage: "🟢You can now confirm the action.",
            onConfirm: onConfirm
        )
    }
}

struct WipeDatabaseModal: View {
    @Binding var showModal: Bool
    let onConfirm: () -> Void
    var onCancel: (() -> Void)?

    var body: some View {
        CountdownConfirmModal(
            showModal: $showModal,
            iconName: "externaldrive.badge.exclamationmark",
            iconColor: .red,
            title: "🟢Wipe Database",
            message: "🟢This will delete settings, profiles, and debug logs, then rebuild the database with default values. Make sure you have a backup before continuing.",
            confirmButtonTitle: "🟢Yes, wipe everything",
            confirmTint: .red,
            confirmDelay: 4,
            countdownMessage: { countdown in
                "🟢Wipe will be available in \(countdown) 🟢seconds"
            },
            readyMessage: "🟢Database wipe can now be confirmed.",
            onConfirm: onConfirm,
            onCancel: onCancel
        )
    }
}

struct ResetProfileModal: View {
    @Binding var showModal: Bool
    let profileName: String
    let onConfirm: () -> Void
    var onCancel: (() -> Void)?

    var body: some View {
        CountdownConfirmModal(
            showModal: $showModal,
            iconName: "arrow.counterclockwise.circle",
            iconColor: .orange,
            title: "🟢Reset Profile “\(profileName)”",
            message: "🟢This will replace the saved tiles with a blank layout that matches your current monitors. All existing tile positions for this profile will be lost.",
            confirmButtonTitle: "🟢Reset this profile",
            confirmTint: .orange,
            confirmDelay: 2,
            countdownMessage: { countdown in
                "🟢Reset available in \(countdown) 🟢seconds"
            },
            readyMessage: "🟢You can now reset this profile.",
            onConfirm: onConfirm,
            onCancel: onCancel
        )
    }
}
