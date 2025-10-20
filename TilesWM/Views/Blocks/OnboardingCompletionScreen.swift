import SwiftUI
import AppKit

/// OnboardingCompletionScreen presents the final celebratory card once onboarding tasks are complete.
struct OnboardingCompletionScreen: View {
    let accent: Color
    let onPrimaryAction: () -> Void

    @State private var animateBadge: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            completionCard

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 36)
        .padding(.vertical, 24)
        .transition(.opacity.combined(with: .scale))
        .onAppear {
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) {
                animateBadge = true
            }
        }
    }

    private var completionCard: some View {
        VStack(spacing: 24) {
            celebrationBadge
                .rotationEffect(.degrees(animateBadge ? 4 : -4))
                .scaleEffect(animateBadge ? 1.03 : 0.97)
                .animation(.easeInOut(duration: 5.6).repeatForever(autoreverses: true), value: animateBadge)

            VStack(spacing: 10) {
                Text("🟢You're all set. Time to make it yours.")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)

                Text("🟢Thanks for adding TilesWM to your toolkit. With the onboarding behind you, it's time to craft advanced profiles, tweak the settings to your liking, and experience the complete feature set to unlock TilesWM's full potential.")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)

            Divider()
                .padding(.top, 4)

            VStack(spacing: 10) {
                supportCallout(
                    icon: "sparkles",
                    prefix: "🟢Need help? Visit",
                    linkTitle: "www.tileswm.app",
                    link: "https://www.tileswm.app",
                    suffix: "🟢for tutorials, FAQs, and expert support."
                )

                supportCallout(
                    icon: "person.2.fill",
                    prefix: "🟢Join our",
                    linkTitle: "🟢Feedback Hub",
                    link: "https://github.com/denissteinhorst/tileswm-feedback-hub",
                    suffix: "🟢to share ideas, connect with the community, and hear directly from the developer."
                )
            }

            footnote

            Button("🟢Let's go!") {
                onPrimaryAction()
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(accent)
            .keyboardShortcut(.defaultAction)
            .padding(.top, 8)
        }
        .padding(.vertical, 28)
        .padding(.horizontal, 32)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(accent.opacity(0.18), lineWidth: 1.2)
        )
        .overlay(celebrationHalo, alignment: .top)
        .shadow(color: accent.opacity(0.18), radius: 32, x: 0, y: 24)
        .frame(maxWidth: min(720, Theme.Window.onboarding.width - 80))
    }

    private var celebrationBadge: some View {
        ZStack {
            Circle()
                .fill(accent.opacity(0.22))
                .blur(radius: 22)

            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [accent.opacity(0.82), accent.opacity(0.6)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 110, height: 110)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.22), lineWidth: 1.4)
                )
                .shadow(color: accent.opacity(0.38), radius: 20, x: 0, y: 18)

            TileCelebrationGlyph(accent: accent)
                .frame(width: 98, height: 98)
        }
        .frame(width: 150, height: 150)
    }

    private var celebrationHalo: some View {
        Circle()
            .fill(accent.opacity(0.12))
            .frame(width: 220, height: 220)
            .blur(radius: 80)
            .offset(y: -110)
            .allowsHitTesting(false)
    }

    private func supportCallout(
        icon: String,
        prefix: String,
        linkTitle: String,
        link: String,
        suffix: String
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(accent.opacity(0.12))
                .frame(width: 34, height: 34)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(accent)
                )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(prefix)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    Button {
                        openURL(link)
                    } label: {
                        Text(linkTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                            .underline()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
                    .onHover(perform: updateCursor)
                }

                Text(suffix)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(accent.opacity(0.10), lineWidth: 1)
        )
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

    private var footnote: some View {
        Text("🟢Access these resources at any time from the Tiles menu → About.")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .lineSpacing(1.5)
            .padding(.top, 2)
            .padding(.horizontal, 24)
    }
}

private struct TileCelebrationGlyph: View {
    let accent: Color
    @State private var shimmer: Bool = false

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let outerCorner = size * 0.24
            let innerCorner = size * 0.20
            let tileCorner = size * 0.18

            ZStack {
                RoundedRectangle(cornerRadius: outerCorner, style: .continuous)
                    .fill(accent.opacity(0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: outerCorner, style: .continuous)
                            .stroke(accent.opacity(0.32), lineWidth: size * 0.015)
                    )

                VStack(spacing: size * 0.08) {
                    RoundedRectangle(cornerRadius: tileCorner, style: .continuous)
                        .fill(accent.opacity(0.65))
                        .frame(height: size * 0.32)

                    HStack(spacing: size * 0.08) {
                        RoundedRectangle(cornerRadius: tileCorner, style: .continuous)
                            .fill(accent.opacity(0.5))

                        RoundedRectangle(cornerRadius: tileCorner, style: .continuous)
                            .fill(accent.opacity(0.3))
                    }
                    .frame(height: size * 0.30)
                }
                .padding(size * 0.14)
                .overlay(
                    RoundedRectangle(cornerRadius: innerCorner, style: .continuous)
                        .stroke(Color.white.opacity(0.2), lineWidth: size * 0.015)
                )

                RoundedRectangle(cornerRadius: outerCorner + size * 0.02, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.05),
                                Color.white.opacity(0.4),
                                Color.white.opacity(0.05)
                            ],
                            startPoint: shimmer ? .leading : .trailing,
                            endPoint: shimmer ? .trailing : .leading
                        ),
                        lineWidth: size * 0.02
                    )
                    .animation(.easeInOut(duration: 3.0).repeatForever(autoreverses: true), value: shimmer)
            }
            .frame(width: size, height: size)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear { shimmer = true }
    }
}
