// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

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
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var utilityKeyInstructionLabel: String {
        if utilityKey.isAlwaysActive {
            return "Always Active-Mode"
        }
        if utilityKeyName.lowercased().contains("button") {
            return utilityKeyName
        }
        return "\"\(utilityKeyName)\"-Key"
    }

    var body: some View {
    let heroHorizontalPadding: CGFloat = 24
        let wrapperPadding: CGFloat = 12
        let spacing: CGFloat = wrapperPadding
        let usableWidth = Theme.Window.onboarding.width - (heroHorizontalPadding * 2)
        let contentWidth = max(usableWidth - (wrapperPadding * 2), 0)
        let collapsedWidth = min(max(108, contentWidth * 0.18), contentWidth / 2.4)
        let expandedWidth = max(contentWidth - (collapsedWidth * 2) - (spacing * 2), collapsedWidth)
    let targetHeight: CGFloat = 200
    let step3Detail = step3InstructionString

        let widthForStep: (Int) -> CGFloat = { index in
            index == activeStep ? expandedWidth : collapsedWidth
        }

        return HStack(alignment: .top, spacing: spacing) {
            OnboardingQuickStepBox(
                index: 1,
                title: LocalizationService.shared.string("onboarding.quick_step.step1_title"),
                detail: LocalizationService.shared.string("onboarding.quick_step.step1_detail"),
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
            .animation(animationStyle, value: widthForStep(1))

            OnboardingQuickStepBox(
                index: 2,
                title: LocalizationService.shared.string("onboarding.quick_step.step2_title"),
                detail: LocalizationService.shared.string("onboarding.quick_step.step2_detail"),
                accent: accent,
                isActive: isFocused && activeStep == 2,
                isComplete: step2Complete,
                isUnlocked: step2Unlocked,
                isInactive: !step2Unlocked,
                animationsDisabled: effectiveAnimationsDisabled,
                disabled: !step2Unlocked,
                primaryButtonTitle: LocalizationService.shared.string("onboarding.quick_step.open_profiles"),
                primaryAction: onOpenProfiles,
                accessoryHeader: AnyView(
                    Text(LocalizationService.shared.string("onboarding.quick_step.what_learn"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                ),
                accessoryBody: AnyView(
                    VStack(alignment: .leading, spacing: 4) {
                        Text(LocalizationService.shared.string("onboarding.quick_step.learn1"))
                        Text(LocalizationService.shared.string("onboarding.quick_step.learn2"))
                        Text(LocalizationService.shared.string("onboarding.quick_step.learn3"))
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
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
            .animation(animationStyle, value: widthForStep(2))

            OnboardingQuickStepBox(
                index: 3,
                title: LocalizationService.shared.string("onboarding.quick_step.step3_title"),
                detail: step3Detail,
                detailRichContent: AnyView(
                    step3InstructionText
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
                    .padding(.top, 8)
                    .clipped()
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
            .animation(animationStyle, value: widthForStep(3))
        }
        .frame(width: usableWidth, alignment: .topLeading)
        .padding(.horizontal, (heroHorizontalPadding + wrapperPadding))
        .padding(.top, 16)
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
        let baseFont = Font.system(size: 13)

        if utilityKey.isAlwaysActive {
            let prefix = Text(LocalizationService.shared.string("onboarding.quick_step.drag_prefix"))
                .font(baseFont)
                .foregroundColor(Color.secondary)
            let modeHighlight = Text("Always Active-Mode")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(accent)
            let suffix = Text(".")
                .font(baseFont)
                .foregroundColor(Color.secondary)
            return prefix + modeHighlight + suffix
        }

        let prefix = Text(LocalizationService.shared.string("onboarding.quick_step.hold_prefix"))
            .font(baseFont)
            .foregroundColor(Color.secondary)

        let keyHighlight = Text(utilityKeyInstructionLabel)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(accent)

        let suffix = Text(LocalizationService.shared.string("onboarding.quick_step.drag_suffix"))
            .font(baseFont)
            .foregroundColor(Color.secondary)

        return prefix + keyHighlight + suffix
    }

    var step3InstructionString: String {
        if utilityKey.isAlwaysActive {
            return LocalizationService.shared.string("onboarding.quick_step.drag_always_active")
        }
        return LocalizationService.shared.string("onboarding.quick_step.hold_and_drag", utilityKeyInstructionLabel)
    }
}
