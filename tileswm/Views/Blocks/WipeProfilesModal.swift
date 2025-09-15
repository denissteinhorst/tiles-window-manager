import SwiftUI
import Combine

struct WipeProfilesModal: View {
    @Binding var showModal: Bool
    let onConfirm: () -> Void
    @State private var isConfirmEnabled = false
    @State private var countdown: Int = 3
    @State private var countdownTimer: AnyCancellable?

    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .edgesIgnoringSafeArea(.all)

            VStack(spacing: 20) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 40))
                    .foregroundColor(.red)

                Text("🟢Wipe All Profile Data")
                    .font(.headline)

                Text("🟢This action will permanently delete all your profile data. This cannot be undone!")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 20)

                VStack(spacing: 6) {
                    Button {
                        onConfirm()
                    } label: {
                        Text("🟢Yes, delete everything")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.large)
                    .disabled(!isConfirmEnabled)

                    Button {
                        showModal = false
                        countdownTimer?.cancel()
                    } label: {
                        Text("🟢Cancel")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .keyboardShortcut(.escape, modifiers: [])
                }
                .frame(width: 250)

                if !isConfirmEnabled {
                    Divider()
                    HStack {
                      Text("🟢Confirm button will be enabled in ")
                      Text("\(countdown)")
                      Text("🟢 seconds")
                    }
                    .foregroundColor(.secondary)
                        .font(.caption)
                        .padding(.top, 10)
                } else {
                    Text("🟢You can now confirm the action.")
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
}
