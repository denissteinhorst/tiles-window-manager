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

    init(cards: [OnboardingCardContent], onCloseRequested: @escaping () -> Void) {
        self.cards = cards
        self.onCloseRequested = onCloseRequested
        _doNotShowAgain = State(initialValue: GlobalStore.shared.suppressOnboarding)
    }

    var body: some View {
        let accent = colorStore.accentColor

        return ZStack {
            backgroundLayer(accent: accent)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 32) {
                    heroHeader(accent: accent)

                    quickStartStrip(accent: accent)

                    GeometryReader { proxy in
                        let available = proxy.size.width
                        cardDeck(accent: accent, availableWidth: available)
                            .frame(maxWidth: .infinity)
                    }
                    .frame(minHeight: 0)

                    footer
                }
                .padding(.horizontal, 44)
                .padding(.vertical, 36)
                .frame(maxWidth: 1024, alignment: .topLeading)
            }
        }
        .frame(
            minWidth: 920,
            idealWidth: 1024,
            maxWidth: .infinity,
            minHeight: 560,
            idealHeight: 680,
            maxHeight: .infinity,
            alignment: .top
        )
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
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }

            Text("You can reopen the onboarding from Settings ▸ General at any time.")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    private func heroHeader(accent: Color) -> some View {
        HStack(alignment: .center, spacing: 36) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Welcome to TilesWM")
                    .font(.system(size: 32, weight: .bold, design: .rounded))

                Text("Craft your workspace with fluid tiles, responsive controls, and layouts that follow your flow.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)

                heroHighlights(accent: accent)
                    .padding(.top, 10)
            }

            Spacer(minLength: 0)

            heroVisual(accent: accent)
                .frame(width: 260, height: 220)
        }
        .padding(30)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(accent.opacity(0.16), lineWidth: 1)
        )
        .shadow(color: accent.opacity(0.18), radius: 28, x: 0, y: 18)
    }

    @ViewBuilder
    private func heroHighlights(accent: Color) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                featureBadges(accent: accent)
            }

            VStack(alignment: .leading, spacing: 10) {
                featureBadges(accent: accent)
            }
        }
    }

    @ViewBuilder
    private func heroVisual(accent: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            accent.opacity(0.78),
                            accent.opacity(0.35)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            VStack(spacing: 12) {
                Image(systemName: "macwindow.on.rectangle")
                    .font(.system(size: 48, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.25), radius: 12, x: 0, y: 8)

                Text("Guided Tiling")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))

                Capsule(style: .continuous)
                    .fill(.white.opacity(0.25))
                    .frame(width: 140, height: 2)

                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)

                    Text("Curated presets")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }

                HStack(spacing: 10) {
                    Image(systemName: "rectangle.connected.to.line.below")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)

                    Text("Adaptive monitors")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .padding(24)
        }
        .shadow(color: accent.opacity(0.35), radius: 30, x: 0, y: 24)
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 1.2)
        )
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

    private func quickStartStrip(accent: Color) -> some View {
        let hasPerm = globalStore.global.hasAccessibilityPerm
        return HStack(spacing: 18) {
            QuickStepItem(
                index: 1,
                title: hasPerm ? "Manage access" : "Grant access",
                detail: hasPerm ? "Open System Settings ▸ Privacy ▸ Accessibility." : "Enable accessibility so TilesWM can guide your windows.",
                accent: accent,
                disabled: false,
                primaryButtonTitle: hasPerm ? "Open Settings" : "Grant Access",
                primaryAction: {
                    if hasPerm {
                        AccessibilityHelper.shared.openAccessibilitySettingsPane()
                    } else {
                        AccessibilityHelper.shared.requestAccessibilityPermissionAndOpenSettings()
                    }
                }
            )

            QuickStepItem(
                index: 2,
                title: "Pick a layout",
                detail: "Choose a preset profile or start from a clean canvas.",
                accent: accent,
                disabled: !hasPerm
            )

            QuickStepItem(
                index: 3,
                title: "Activate & glide",
                detail: "Hold your utility key and drag to snap instantly.",
                accent: accent,
                disabled: !hasPerm
            )
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(accent.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.08), radius: 18, x: 0, y: 10)
    }

    private func cardDeck(accent: Color, availableWidth: CGFloat) -> some View {
        LazyVGrid(columns: cardGridColumns(for: availableWidth), alignment: .leading, spacing: 24) {
            ForEach(Array(cards.enumerated()), id: \.offset) { _, card in
                OnboardingCard(content: card, accent: accent)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func cardGridColumns(for availableWidth: CGFloat) -> [GridItem] {
        let cardWidth: CGFloat = 288
        let spacing: CGFloat = 24
        // Estimate columns that fit into available width
        let columns = max(1, min(3, Int(floor((availableWidth + spacing) / (cardWidth + spacing)))))
        return Array(repeating: GridItem(.flexible(minimum: 260, maximum: 320), spacing: spacing, alignment: .top), count: columns)
    }

    private func backgroundLayer(accent: Color) -> some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let height = max(proxy.size.height, 1)

            let gradient = LinearGradient(
                colors: [
                    Color(nsColor: .windowBackgroundColor),
                    accent.opacity(0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            gradient
                .overlay(
                    ZStack {
                        Circle()
                            .fill(accent.opacity(0.18))
                            .frame(width: max(width * 0.6, 360))
                            .blur(radius: 70)
                            .offset(x: width * 0.35, y: -height * 0.25)

                        Circle()
                            .fill(accent.opacity(0.12))
                            .frame(width: max(width * 0.7, 420))
                            .blur(radius: 90)
                            .offset(x: -width * 0.4, y: height * 0.45)

                        Circle()
                            .fill(Color.white.opacity(0.12))
                            .frame(width: 260)
                            .blur(radius: 40)
                            .offset(x: -width * 0.25, y: -height * 0.35)
                    }
                )
                .ignoresSafeArea()
        }
    }
}

private struct QuickStepItem: View {
    let index: Int
    let title: String
    let detail: String
    let accent: Color
    var disabled: Bool = false
    var primaryButtonTitle: String? = nil
    var primaryAction: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(index)")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(stepGradient)
                )
                .shadow(color: accent.opacity(0.45), radius: 8, x: 0, y: 6)

            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))

                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(1.5)

                if let label = primaryButtonTitle, let action = primaryAction {
                    Button(label) { action() }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                        .padding(.top, 2)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.thinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(accent.opacity(colorScheme == .dark ? 0.18 : 0.12), lineWidth: 0.8)
        )
        .opacity(disabled ? 0.5 : 1.0)
        .allowsHitTesting(!disabled || primaryAction != nil)
    }

    private var stepGradient: LinearGradient {
        LinearGradient(
            colors: [
                accent,
                accent.opacity(0.6)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

private struct OnboardingCard: View {
    let content: OnboardingCardContent
    let accent: Color

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(heroGradient)

                onboardingImage(named: content.imageName)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 110)
                    .shadow(color: .black.opacity(0.12), radius: 9, x: 0, y: 6)
            }
            .frame(height: 140)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.3), lineWidth: 1)
            )

            Text(content.title)
                .font(.system(size: 19, weight: .semibold, design: .rounded))

            Text(content.description)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(2)

            Spacer(minLength: 8)

            Button(content.buttonTitle) {
                content.action()
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 288, height: 320, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(accent.opacity(colorScheme == .dark ? 0.24 : 0.14), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.12), radius: 20, x: 0, y: 14)
    }

    private var heroGradient: LinearGradient {
        LinearGradient(
            colors: [
                accent.opacity(colorScheme == .dark ? 0.55 : 0.35),
                accent.opacity(colorScheme == .dark ? 0.22 : 0.16)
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
