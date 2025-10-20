import SwiftUI

/// OnboardingOptions hosts the divider, animation toggle, suppression toggle, and skip button.
struct OnboardingOptions: View {
    @Binding var disableAnimations: Bool
    @Binding var doNotShowAgain: Bool
    let onSkip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
                .opacity(0.35)
                .padding(.horizontal, 40)
                .padding(.top, 6)
                .padding(.bottom, 24)

            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $disableAnimations) {
                        Text("🟢Disable Animations & Effects")
                    }
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .padding(.bottom, 4)

                    HStack(alignment: .center, spacing: 10) {
                        Toggle(isOn: $doNotShowAgain) {
                            Text("🟢Do not show again.")
                        }
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13))

                        Text("|")
                            .foregroundStyle(.secondary)

                        Text("🟢Tap Settings ▸ General to revisit the onboarding whenever you want.")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }
                }
                .tint(Color.secondary.opacity(0.6))
                .padding(.horizontal, 40)

                Spacer()

                Button("🟢Skip Onboarding") {
                    onSkip()
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(Color.secondary.opacity(0.55))
                .help("Skip the onboarding for now")
                .controlSize(.large)
                .padding(.trailing, 40)
            }
        }
        .padding(.bottom, 30)
    }
}
