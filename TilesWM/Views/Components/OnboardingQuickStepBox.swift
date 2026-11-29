// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

/// OnboardingQuickStepBox describes an individual step card inside the onboarding quick stepper.
struct OnboardingQuickStepBox: View {
    enum DisplayMode {
        case expanded
        case collapsed
    }

    let index: Int
    let title: String
    let detail: String
    var detailRichContent: AnyView? = nil
    let accent: Color
    var isActive: Bool = false
    var isComplete: Bool = false
    var isUnlocked: Bool = true
    var isInactive: Bool = false
    var animationsDisabled: Bool = false
    var disabled: Bool = false
    var primaryButtonTitle: String? = nil
    var primaryAction: (() -> Void)? = nil
    var accessory: AnyView? = nil
    // Optional split accessory content to allow measuring only the body (e.g., bullet list)
    var accessoryHeader: AnyView? = nil
    var accessoryBody: AnyView? = nil
    var permissionRows: [OnboardingPermissionRow.Model] = []
    var displayMode: DisplayMode = .expanded
    var fixedHeight: CGFloat? = nil
    var onBadgeTapped: (() -> Void)? = nil
    var footnote: String? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var accessoryBodyHeight: CGFloat = 0

    var body: some View {
        let card = cardShell(
            padding: displayMode == .expanded
                ? EdgeInsets(top: 18, leading: 18, bottom: 18, trailing: 18)
                : EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16),
            alignment: displayMode == .expanded ? .topLeading : .top
        ) {
            if displayMode == .expanded {
                expandedContent
            } else {
                collapsedContent
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if displayMode == .collapsed, let onBadgeTapped = onBadgeTapped {
                onBadgeTapped()
            }
        }

        return card
            .frame(height: fixedHeight, alignment: .top)
    }

    private var animationStyle: Animation? {
        animationsDisabled ? .none : .spring(response: 0.6, dampingFraction: 0.82, blendDuration: 0.2)
    }

    private func cardShell<Content: View>(
        padding insets: EdgeInsets,
        alignment: Alignment,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let cornerRadius: CGFloat = 22

        return ZStack {
            // Background layer with animations
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(cardBackgroundColor)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(borderColor, lineWidth: 1.2)
                )
                .overlay(
                    Group {
                        if isActive && !animationsDisabled {
                            ZStack {
                                MagicGlow(cornerRadius: cornerRadius, color: accent)
                                RunningBorderGlow(cornerRadius: cornerRadius, color: accent)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                            .allowsHitTesting(false)
                        }
                    }
                )
                .shadow(color: shadowColor, radius: shadowRadius, x: 0, y: shadowYOffset)
                .opacity(cardOpacity)
                .animation(animationStyle, value: cardBackgroundColor)
                .animation(animationStyle, value: borderColor)
                .animation(animationStyle, value: shadowColor)
                .animation(animationStyle, value: shadowRadius)
                .animation(animationStyle, value: shadowYOffset)
                .animation(animationStyle, value: cardOpacity)

            // Content layer with NO animations
            content()
                .frame(maxWidth: .infinity, alignment: alignment)
                .frame(maxHeight: .infinity, alignment: alignment)
                .padding(insets)
                .transaction { transaction in
                    transaction.animation = nil
                }
        }
        .allowsHitTesting(!disabled || primaryAction != nil)
    }

    @ViewBuilder
    private var expandedContent: some View {
        HStack(alignment: .top, spacing: 12) {
            stepBadge

            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 15, weight: .bold))

                if let detailRichContent {
                    detailRichContent
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(2)
                } else {
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(2)
                }

                if hasExpandedBottomContent {
                    bottomContent
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var collapsedContent: some View {
        VStack(alignment: .center, spacing: 10) {
            stepBadge

            // Center the title + description together in the remaining space
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(spacing: 6) {
                    Text(sanitizedTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isInactive ? Color.secondary.opacity(0.8) : .primary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .padding(.bottom, 12)
                        .padding(.top, -6)

                    if !sanitizedDetail.isEmpty {
                        Text(sanitizedDetail)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity)
    }

    private var hasAccessory: Bool { accessory != nil || accessoryHeader != nil || accessoryBody != nil }
    private var hasPrimaryAction: Bool { primaryButtonTitle != nil && primaryAction != nil }
    private var hasPermissionRows: Bool { !permissionRows.isEmpty }
    private var hasExpandedBottomContent: Bool {
        displayMode == .expanded && (hasAccessory || hasPrimaryAction || hasPermissionRows || (footnote != nil && !(footnote?.isEmpty ?? true)))
    }

    @ViewBuilder
    private var bottomContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            if hasPermissionRows {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(permissionRows) { row in
                        OnboardingPermissionRow(accent: accent, model: row)
                            .transaction { transaction in
                                transaction.animation = nil
                            }
                    }
                }
                .padding(.top, 12)
                .transaction { transaction in
                    transaction.animation = nil
                }
            }

            // New API path: use header/body split so we can size the square button
            if accessory != nil || accessoryHeader != nil || accessoryBody != nil {
                // If only legacy accessory provided, fall back to original layout
                if let legacyAccessory = accessory, accessoryHeader == nil && accessoryBody == nil {
                    HStack(alignment: .bottom, spacing: 12) {
                        legacyAccessory
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if let label = primaryButtonTitle, let action = primaryAction {
                            squareActionButton(size: 60, label: label, action: action)
                                .padding(.trailing, 8)
                        }
                    }
                } else {
                    // Header/body provided: measure only the body (list) to size the button
                    HStack(alignment: .bottom, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            if let header = accessoryHeader {
                                header
                            }
                            if let body = accessoryBody {
                                body
                                    .background(GeometryReader { geo in
                                        Color.clear
                                            .preference(key: AccessoryBodyHeightPreferenceKey.self, value: geo.size.height)
                                    })
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if let label = primaryButtonTitle, let action = primaryAction {
                            squareActionButton(size: accessoryBodyHeight, label: label, action: action)
                                .layoutPriority(2)
                                .padding(.trailing, 8)
                                .transaction { transaction in
                                    transaction.animation = nil
                                }
                        }
                    }
                    .onPreferenceChange(AccessoryBodyHeightPreferenceKey.self) { value in
                        // Adopt exact height of the list (body). Keep a minimum for usability if desired.
                        accessoryBodyHeight = max(1, value) // exact as requested
                    }
                }
            } else if let label = primaryButtonTitle, let action = primaryAction {
                Button(label) { action() }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .tint(isActive ? accent : accent.opacity(0.45))
                    .disabled(disabled)
                    .frame(maxWidth: .infinity)
                    .transaction { transaction in
                        transaction.animation = nil
                    }
            }

            // Footnote intentionally removed from rendering per product decision
        }
    }

    private var stepGradient: LinearGradient {
        let baseColor = isUnlocked ? accent : Color.gray
        return LinearGradient(
            colors: [
                baseColor,
                baseColor.opacity(0.6)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    @ViewBuilder
    private var stepBadge: some View {
        let badge = Group {
            if isComplete {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
                    .frame(width: 34, height: 34)
                    .background(
                        Circle()
                            .fill(Color.green)
                    )
                    .shadow(color: Color.green.opacity(0.5), radius: 10, x: 0, y: 8)
                    .accessibilityLabel(Text(LocalizationService.shared.string("onboarding.step_completed", "\(index)")))
            } else {
                Text("\(index)")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(
                        Circle()
                            .fill(stepGradient)
                    )
                    .shadow(color: (isUnlocked ? accent : Color.gray).opacity(0.5), radius: 10, x: 0, y: 8)
                    .accessibilityLabel(Text(isUnlocked ? LocalizationService.shared.string("onboarding.step_active", "\(index)") : LocalizationService.shared.string("onboarding.step_locked", "\(index)")))
            }
        }

        if let onBadgeTapped = onBadgeTapped {
            Button(action: onBadgeTapped) {
                badge
            }
            .buttonStyle(.plain)
            .help("Click to view this step")
        } else {
            badge
        }
    }

    private var cardBackgroundColor: Color {
        if isInactive {
            return colorScheme == .dark ? Color(white: 0.12) : Color(white: 0.96)
        }
        return colorScheme == .dark ? Color(white: 0.15) : Color.white
    }

    private var borderColor: Color {
        if isInactive {
            return Color.gray.opacity(0.2)
        }
        return accent.opacity(colorScheme == .dark ? 0.22 : 0.16)
    }

    private var shadowColor: Color {
        if isActive {
            return accent.opacity(0.25)
        }
        return Color.black.opacity(displayMode == .expanded ? 0.08 : 0.06)
    }

    private var shadowRadius: CGFloat {
        if displayMode == .expanded {
            return isActive ? 20 : 12
        }
        return isActive ? 14 : 8
    }

    private var shadowYOffset: CGFloat {
        if displayMode == .expanded {
            return isActive ? 10 : 6
        }
        return isActive ? 6 : 3
    }

    private var cardOpacity: Double {
        if isInactive {
            return 0.4
        }
        return disabled ? 0.5 : 1.0
    }

    private var sanitizedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var sanitizedDetail: String {
        detail.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Preference Keys

private struct AccessoryBodyHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - Helpers

private extension OnboardingQuickStepBox {
    @ViewBuilder
    func squareActionButton(size: CGFloat, label: String, action: @escaping () -> Void) -> some View {
        // Guard against zero before the preference resolves; hide until we have a size
        if size <= 1 {
            Color.clear.frame(width: 1, height: 1)
        } else {
            // Make the button wider so the text fits better while keeping height exact
            let widthFactor: CGFloat = 1.6
            let buttonWidth: CGFloat = max(size, size * widthFactor)
            Button(action: action) {
                VStack(spacing: 6) {
                    Image(systemName: "folder.badge.gearshape")
                        .font(.system(size: max(14, size * 0.32), weight: .semibold))
                        .foregroundStyle(Color.white)
                        .accessibilityHidden(true)

                    // Fit the title in 1 line if possible, scale down as needed
                    Text(label.trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(.system(size: max(9, size * 0.18), weight: .semibold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(width: buttonWidth, height: size)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill((isActive ? accent : accent.opacity(0.45)))
                )
            }
            .buttonStyle(.plain) // avoid intrinsic paddings from bordered styles
            .disabled(disabled)
            .help(label)
            .transaction { transaction in
                transaction.animation = nil
            }
        }
    }
}
