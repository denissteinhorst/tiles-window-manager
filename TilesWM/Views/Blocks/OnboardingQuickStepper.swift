import SwiftUI

/// OnboardingQuickStepper coordinates the three onboarding step cards, sizing and animating them together.
struct OnboardingQuickStepper: View {
    let accent: Color
    let disableAnimations: Bool
    let isFocused: Bool
    let coreSetupComplete: Bool
    let hasProfile: Bool
    let hasProfileWithTiles: Bool
    let step3Completed: Bool
    let permissionRows: [OnboardingPermissionRow.Model]
    let onOpenProfiles: () -> Void
    let utilityKey: UtilityKey

    private var step1Complete: Bool { coreSetupComplete }
    private var step2Complete: Bool { hasProfileWithTiles }

    private var activeStep: Int {
        if !step1Complete { return 1 }
        if !step2Complete { return 2 }
        return 3
    }

    private var effectiveAnimationsDisabled: Bool { disableAnimations || !isFocused }

    var body: some View {
        let heroHorizontalPadding: CGFloat = 24
        let wrapperPadding: CGFloat = 12
        let spacing: CGFloat = wrapperPadding
        let usableWidth = Theme.Window.onboarding.width - (heroHorizontalPadding * 2)
        let contentWidth = max(usableWidth - (wrapperPadding * 2), 0)
        let collapsedWidth = min(max(108, contentWidth * 0.18), contentWidth / 2.4)
        let expandedWidth = max(contentWidth - (collapsedWidth * 2) - (spacing * 2), collapsedWidth)
        let targetHeight: CGFloat = 200

        let widthForStep: (Int) -> CGFloat = { index in
            index == activeStep ? expandedWidth : collapsedWidth
        }

        return HStack(alignment: .top, spacing: spacing) {
            OnboardingQuickStepBox(
                index: 1,
                title: "🟢Essential setup",
                detail: "🟢Give TilesWM the essentials so it can manage windows, start with macOS, and keep you informed.",
                accent: accent,
                isActive: isFocused && activeStep == 1,
                isComplete: step1Complete,
                animationsDisabled: effectiveAnimationsDisabled,
                permissionRows: permissionRows,
                displayMode: activeStep == 1 ? .expanded : .collapsed,
                fixedHeight: targetHeight
            )
            .frame(width: widthForStep(1), alignment: .topLeading)

            OnboardingQuickStepBox(
                index: 2,
                title: "🟢First Profile & Tile",
                detail: "🟢Tell TilesWM where windows belong. Proceed and let the on-screen guide show you how.",
                accent: accent,
                isActive: isFocused && activeStep == 2,
                isComplete: step2Complete,
                isInactive: (!step1Complete) || step2Complete,
                animationsDisabled: effectiveAnimationsDisabled,
                disabled: (!step1Complete) || step2Complete,
                primaryButtonTitle: "🟢Open Profiles",
                primaryAction: onOpenProfiles,
                displayMode: activeStep == 2 ? .expanded : .collapsed,
                fixedHeight: targetHeight
            )
            .frame(width: widthForStep(2), alignment: .topLeading)

            OnboardingQuickStepBox(
                index: 3,
                title: "🟢Try it out",
                detail: "🟢Hold the utility key while dragging this onboarding window — release over a highlighted tile to snap it into place instantly.",
                accent: accent,
                isActive: isFocused && activeStep == 3,
                isComplete: step3Completed,
                isInactive: !hasProfile,
                animationsDisabled: effectiveAnimationsDisabled,
                accessory: AnyView(
                    VStack(alignment: .leading, spacing: 2) {
                        Text("🟢Your Utility Key:")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)

                        OnboardingUtilityKeyBadge(key: utilityKey, forWhiteBackground: false)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                ),
                displayMode: activeStep == 3 ? .expanded : .collapsed,
                fixedHeight: targetHeight
            )
            .frame(width: widthForStep(3), alignment: .topLeading)
        }
        .frame(width: usableWidth, alignment: .topLeading)
        .padding(.horizontal, (heroHorizontalPadding + wrapperPadding))
        .padding(.top, 16)
        .animation(animationStyle, value: activeStep)
        .animation(animationStyle, value: step1Complete)
        .animation(animationStyle, value: step2Complete)
        .animation(animationStyle, value: step3Completed)
    }

    private var animationStyle: Animation? {
        disableAnimations ? .none : .spring(response: 0.62, dampingFraction: 0.82, blendDuration: 0.18)
    }
}
