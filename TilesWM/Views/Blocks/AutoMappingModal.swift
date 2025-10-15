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

                Text("🟢New Profile with Auto-Mapping")
                    .font(.headline)

                Text("🟢Arrange your windows on each monitor as desired, then click \"Generate Tiles\" to capture them. The TilesWM window will be ignored.")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)

                VStack(spacing: 8) {
                    Button {
                        onGenerate()
                    } label: {
                        Text("🟢Generate Tiles")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ColorStore.shared.accentColor)
                    .controlSize(.large)
                    .keyboardShortcut(.return, modifiers: [])

                    Button {
                        onCancel()
                    } label: {
                        Text("🟢Cancel")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .keyboardShortcut(.escape, modifiers: [])
                }

                Divider()

                Text("🟢Note: Auto-mapped profiles may need minor alignment tweaks. You can fine-tune tiles later in the Profile Editor.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            .padding(.horizontal, 24)
            .padding(.top, 32)
            .padding(.bottom, 24)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(NSColor.windowBackgroundColor))
                    .shadow(color: Color.black.opacity(0.2), radius: 10)
            )
            .frame(width: 400)
    }
    }
}
