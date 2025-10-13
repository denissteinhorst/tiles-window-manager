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
    private let cards: [OnboardingCardContent]
    private let onCloseRequested: () -> Void

    @State private var doNotShowAgain: Bool

    init(cards: [OnboardingCardContent], onCloseRequested: @escaping () -> Void) {
        self.cards = cards
        self.onCloseRequested = onCloseRequested
        _doNotShowAgain = State(initialValue: GlobalStore.shared.suppressOnboarding)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Welcome to TilesWM")
                    .font(.system(size: 28, weight: .bold))
                Text("Get started by exploring the core features below.")
                    .font(.system(size: 15))
                    .foregroundColor(.secondary)
            }

            HStack(alignment: .top, spacing: 24) {
                ForEach(Array(cards.enumerated()), id: \.offset) { _, card in
                    OnboardingCard(content: card)
                }
            }

            Spacer()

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

            HStack {
                Spacer()
                Button("Close") {
                    onCloseRequested()
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accentColor(ColorStore.shared.accentColor)
        .tint(ColorStore.shared.accentColor)
        .background(Color(NSColor.windowBackgroundColor))
    }
}

private struct OnboardingCard: View {
    let content: OnboardingCardContent

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(content.title)
                .font(.system(size: 20, weight: .semibold))

            onboardingImage(named: content.imageName)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                )

            Text(content.description)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            Button(content.buttonTitle) {
                content.action()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(20)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 300)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.primary.opacity(0.03))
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
