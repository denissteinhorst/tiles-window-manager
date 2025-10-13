import SwiftUI
import Combine
import AppKit

struct OnboardingCardContent {
    let title: String
    let imageName: String
    let description: String
    let buttonTitle: String
    let action: () -> Void
}

struct OnboardingView: View {
    @ObservedObject private var globalStore = GlobalStore.shared
    @ObservedObject private var colorStore = ColorStore.shared
    private let cards: [OnboardingCardContent]
    private let onCloseRequested: () -> Void

    @State private var doNotShowAgain: Bool

    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 260), spacing: 20, alignment: .top)]
    }

    init(cards: [OnboardingCardContent], onCloseRequested: @escaping () -> Void) {
        self.cards = cards
        self.onCloseRequested = onCloseRequested
        _doNotShowAgain = State(initialValue: GlobalStore.shared.suppressOnboarding)
    }

    var body: some View {
        let accent = colorStore.accentColor

        return ZStack {
            LinearGradient(
                colors: [
                    Color(nsColor: .windowBackgroundColor),
                    accent.opacity(0.06)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 28) {
                    heroHeader(accent: accent)

                    LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 20) {
                        ForEach(Array(cards.enumerated()), id: \.offset) { _, card in
                            OnboardingCard(content: card, accent: accent)
                        }
                    }

                    footer
                }
                .padding(.vertical, 36)
                .padding(.horizontal, 32)
                .frame(maxWidth: 860)
                .frame(maxWidth: .infinity)
            }
        }
        .accentColor(accent)
        .tint(accent)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 16) {
            Divider()
                .opacity(0.35)

            HStack(spacing: 16) {
                Toggle(isOn: $doNotShowAgain) {
                    Text("Do not show again.")
                }
                .toggleStyle(.checkbox)
                .font(.system(size: 13))
                .onChange(of: doNotShowAgain) { _, newValue in
                    globalStore.updateSuppressOnboarding(newValue)
                }
                .onReceive(globalStore.$suppressOnboarding) { newValue in
                    if newValue != doNotShowAgain {
                        doNotShowAgain = newValue
                    }
                }

                Spacer()

                Button("Get Started") {
                    onCloseRequested()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }

            Text("You can reopen the onboarding from Settings ▸ General at any time.")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    private func heroHeader(accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    accent.opacity(0.75),
                                    accent.opacity(0.55)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 64, height: 64)

                    Image(systemName: "rectangle.grid.3x2.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.2), radius: 6, x: 0, y: 4)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Welcome to TilesWM")
                        .font(.system(size: 30, weight: .bold))

                    Text("A guided setup to help you tile windows the Apple way—thoughtful, delightful, and fully in control.")
                        .font(.system(size: 15))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            ViewThatFits(in: .vertical) {
                HStack(spacing: 12) {
                    featureBadges(accent: accent)
                }

                VStack(alignment: .leading, spacing: 8) {
                    featureBadges(accent: accent)
                }
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(accent.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: accent.opacity(0.16), radius: 24, x: 0, y: 16)
    }

    @ViewBuilder
    private func featureBadges(accent: Color) -> some View {
        featureBadge(title: "Personal layouts", systemImage: "sparkles", accent: accent)
        featureBadge(title: "Multi-monitor ready", systemImage: "display.2", accent: accent)
        featureBadge(title: "Shortcut friendly", systemImage: "command", accent: accent)
    }

    private func featureBadge(title: String, systemImage: String, accent: Color) -> some View {
        Label(title, systemImage: systemImage)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule(style: .continuous)
                    .fill(accent.opacity(0.12))
            )
    }
}

private struct OnboardingCard: View {
    let content: OnboardingCardContent
    let accent: Color

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(content.title)
                .font(.system(size: 20, weight: .semibold))

            onboardingImage(named: content.imageName)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .frame(height: 140)
                .padding(16)
                .background(imageBackground)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.white.opacity(colorScheme == .dark ? 0.18 : 0.35), lineWidth: 1)
                )

            Text(content.description)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            Button(content.buttonTitle) {
                content.action()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: 320, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.25 : 0.1), radius: 18, x: 0, y: 12)
    }

    private var imageBackground: LinearGradient {
        LinearGradient(
            colors: [
                accent.opacity(colorScheme == .dark ? 0.45 : 0.28),
                accent.opacity(0.08)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func onboardingImage(named name: String) -> Image {
        if let nsImage = NSImage(named: name) {
            return Image(nsImage: nsImage)
        }
        if let systemImage = NSImage(systemSymbolName: "rectangle.grid.2x2", accessibilityDescription: nil) {
            return Image(nsImage: systemImage)
        }
        return Image(systemName: "rectangle.grid.2x2")
    }
}
