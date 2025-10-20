import SwiftUI
#if os(macOS)
import AppKit
#endif

/// OnboardingQuickStepper coordinates the three onboarding step cards, sizing and animating them together.
struct OnboardingQuickStepper: View {
    @Environment(\.colorScheme) private var colorScheme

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

    @State private var selectedStep: Int? = nil
    @State private var hasManualSelection: Bool = false

    private var step1Complete: Bool { coreSetupComplete }
    private var step2Complete: Bool { hasProfileWithTiles }

    // Track which steps have been unlocked (become available at least once)
    private var step1Unlocked: Bool { true } // Always unlocked
    private var step2Unlocked: Bool { step1Complete }
    private var step3Unlocked: Bool { step2Complete }

    // Active step based on progress
    private var progressStep: Int {
        if !step1Complete { return 1 }
        if !step2Complete { return 2 }
        return 3
    }

    // Currently displayed step (can be manually selected or follows progress)
    private var activeStep: Int {
        selectedStep ?? progressStep
    }

    private var effectiveAnimationsDisabled: Bool { disableAnimations || !isFocused }

    private var utilityKeyName: String {
        utilityKey.displayName
            .replacingOccurrences(of: "🟢", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var utilityKeyInstructionLabel: String {
        if utilityKeyName.lowercased().contains("button") {
            return utilityKeyName
        }
        return "\(utilityKeyName) key"
    }

    var body: some View {
    let heroHorizontalPadding: CGFloat = 24
        let wrapperPadding: CGFloat = 12
        let spacing: CGFloat = wrapperPadding
        let usableWidth = Theme.Window.onboarding.width - (heroHorizontalPadding * 2)
        let contentWidth = max(usableWidth - (wrapperPadding * 2), 0)
        let collapsedWidth = min(max(108, contentWidth * 0.18), contentWidth / 2.4)
        let expandedWidth = max(contentWidth - (collapsedWidth * 2) - (spacing * 2), collapsedWidth)
    let targetHeight: CGFloat = 224
    let step3Detail = step3InstructionString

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
                isUnlocked: step1Unlocked,
                animationsDisabled: effectiveAnimationsDisabled,
                permissionRows: permissionRows,
                displayMode: activeStep == 1 ? .expanded : .collapsed,
                fixedHeight: targetHeight,
                onBadgeTapped: {
                    if progressStep == 1 {
                        selectedStep = nil
                        hasManualSelection = false
                    } else {
                        selectedStep = 1
                        hasManualSelection = true
                    }
                }
            )
            .frame(width: widthForStep(1), alignment: .topLeading)

            OnboardingQuickStepBox(
                index: 2,
                title: "🟢First Profile & Tile",
                detail: "🟢Get started with the fundamentals.",
                accent: accent,
                isActive: isFocused && activeStep == 2,
                isComplete: step2Complete,
                isUnlocked: step2Unlocked,
                isInactive: !step2Unlocked,
                animationsDisabled: effectiveAnimationsDisabled,
                disabled: !step2Unlocked,
                primaryButtonTitle: "🟢Open Profiles",
                primaryAction: onOpenProfiles,
                accessory: AnyView(
                    VStack(alignment: .leading, spacing: 8) {
                        Text("What you’ll learn")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 8)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("• Create a base profile")
                            Text("• Edit the profile you just made")
                            Text("• Draw and customize tiles to fit your workflow")
                        }
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                ),
                displayMode: activeStep == 2 ? .expanded : .collapsed,
                fixedHeight: targetHeight,
                onBadgeTapped: step2Unlocked ? {
                    if progressStep == 2 {
                        selectedStep = nil
                        hasManualSelection = false
                    } else {
                        selectedStep = 2
                        hasManualSelection = true
                    }
                } : nil
            )
            .frame(width: widthForStep(2), alignment: .topLeading)

            OnboardingQuickStepBox(
                index: 3,
                title: "🟢Try it out",
                detail: step3Detail,
                detailRichContent: AnyView(
                    step3InstructionText
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                ),
                accent: accent,
                isActive: isFocused && activeStep == 3,
                isComplete: step3Completed,
                isUnlocked: step3Unlocked,
                isInactive: !step3Unlocked,
                animationsDisabled: effectiveAnimationsDisabled,
                accessory: AnyView(
                    HStack {
                        Spacer(minLength: 0)
                        Image(decorative: "OnboardingPictogram")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 82)
                            .layoutPriority(1)
                            .accessibilityHidden(true)
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 18)
                    .padding(.leading, -32)
                ),
                displayMode: activeStep == 3 ? .expanded : .collapsed,
                fixedHeight: targetHeight,
                onBadgeTapped: step3Unlocked ? {
                    if progressStep == 3 {
                        selectedStep = nil
                        hasManualSelection = false
                    } else {
                        selectedStep = 3
                        hasManualSelection = true
                    }
                } : nil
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
        .onChange(of: progressStep) { _, _ in
            // Only auto-advance if user hasn't manually selected a step
            if !hasManualSelection {
                selectedStep = nil // Let it follow progress
            }
        }
        .onChange(of: step1Complete) { _, isComplete in
            // Only clear manual selection if the user is following progress naturally
            if isComplete && activeStep == 1 && !hasManualSelection {
                selectedStep = nil
            }
        }
        .onChange(of: step2Complete) { _, isComplete in
            if isComplete && activeStep == 2 && !hasManualSelection {
                selectedStep = nil
            }
        }
    }

    private var animationStyle: Animation? {
        disableAnimations ? .none : .spring(response: 0.62, dampingFraction: 0.82, blendDuration: 0.18)
    }
}

// MARK: - Step 3 Helpers

private extension OnboardingQuickStepper {
    var step3InstructionText: Text {
        let prefix = Text("🟢Hold ")
        let suffix = Text(" while dragging this onboarding window — release over a highlighted tile to snap it into place instantly.")

        if let inlineBadgeText = inlineUtilityKeyText {
            return prefix + inlineBadgeText + suffix
        }

        return Text(step3InstructionString)
    }

    var inlineUtilityKeyText: Text? {
#if os(macOS)
        let badge = OnboardingUtilityKeyBadge(key: utilityKey, forWhiteBackground: false)
            .fixedSize()
            .environment(\.colorScheme, colorScheme)

        let renderer = ImageRenderer(content: badge)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2

        if let image = renderer.nsImage {
            return Text(Image(nsImage: image)).baselineOffset(-1)
        }
#endif
        return nil
    }

    var step3InstructionString: String {
        "🟢Hold \(utilityKeyInstructionLabel) while dragging this onboarding window — release over a highlighted tile to snap it into place instantly."
    }
}
