import SwiftUI

struct AutoMappingModal: View {
    var onGenerate: () -> Void
    var onCancel: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .edgesIgnoringSafeArea(.all)
            // Card-style content similar to SettingsDebugModal
            VStack(spacing: 20) {
                Image(systemName: "rectangle.3.offgrid")
                    .font(.system(size: 40))
                    .foregroundColor(ColorStore.shared.accentColor)

                Text("Create Profile from Current Windows")
                    .font(.headline)

                Text("Arrange all windows on each monitor exactly how you want them in the new profile. When you're ready, click Generate to capture tiles from the current layout.")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)

                VStack(spacing: 8) {
                    Button {
                        onGenerate()
                    } label: {
                        Text("Generate my Tiles")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.return, modifiers: [])

                    Button {
                        onCancel()
                    } label: {
                        Text("Cancel")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .keyboardShortcut(.escape, modifiers: [])
                }

                Divider()

                Text("Note: Auto-mapped profiles may need minor alignment tweaks. You can fine-tune tiles later in the Profile Editor.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(NSColor.windowBackgroundColor))
                    .shadow(color: Color.black.opacity(0.2), radius: 10)
            )
            .frame(width: 400)
    }
    }
}
