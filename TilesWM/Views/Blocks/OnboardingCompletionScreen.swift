import SwiftUI
import AppKit

/// OnboardingCompletionScreen presents the final celebratory card once onboarding tasks are complete.
struct OnboardingCompletionScreen: View {
    let accent: Color
    let onPrimaryAction: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            VStack(spacing: 0) {
                VStack(spacing: 20) {
                    Image(systemName: "sparkles.rectangle.stack")
                        .font(.system(size: 52, weight: .semibold))
                        .foregroundStyle(accent)
                        .shadow(color: accent.opacity(0.35), radius: 16, x: 0, y: 12)

                    Text("🟢You're all set. Time to make it yours.")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)

                    Text("🟢Thanks for adding TilesWM to your toolkit. With the onboarding behind you, it's time to craft advanced profiles, tweak every setting, and experience the complete feature set to unlock TilesWM's full potential.")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 8) {
                        supportLinks
                        communityLinks
                    }
                }
                .padding(24)
                .frame(maxWidth: 720)
                .background(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(accent.opacity(0.18), lineWidth: 1)
                )
                .shadow(color: accent.opacity(0.22), radius: 30, x: 0, y: 22)
                .frame(maxWidth: .infinity)

                Button("🟢Lets go!") {
                    onPrimaryAction()
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .padding(.top, 36)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity.combined(with: .scale))
    }

    private var supportLinks: some View {
        HStack(spacing: 4) {
            Text("🟢Need help? Visit")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)

            Button {
                openURL("https://www.tileswm.app")
            } label: {
                Text("www.tileswm.app")
                    .font(.system(size: 13, weight: .semibold))
                    .underline()
            }
            .buttonStyle(.plain)
            .foregroundStyle(accent)
            .onHover(perform: updateCursor)

            Text("🟢for tutorials, FAQs, and expert support.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var communityLinks: some View {
        HStack(spacing: 4) {
            Text("🟢Join our")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)

            Button {
                openURL("https://github.com/denissteinhorst/tileswm-feedback-hub")
            } label: {
                Text("🟢Feedback Hub")
                    .font(.system(size: 13, weight: .semibold))
                    .underline()
            }
            .buttonStyle(.plain)
            .foregroundStyle(accent)
            .onHover(perform: updateCursor)

            Text("🟢to share ideas, connect with the community, and hear directly from the developer.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func openURL(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    private func updateCursor(_ hovering: Bool) {
        if hovering {
            NSCursor.pointingHand.push()
        } else {
            NSCursor.pop()
        }
    }
}
