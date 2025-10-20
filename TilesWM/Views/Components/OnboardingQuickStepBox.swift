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
    var permissionRows: [OnboardingPermissionRow.Model] = []
    var displayMode: DisplayMode = .expanded
    var fixedHeight: CGFloat? = nil
    var onBadgeTapped: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme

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
        .animation(animationStyle, value: displayMode)
        .animation(animationStyle, value: isActive)
        .animation(animationStyle, value: isComplete)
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

        return content()
            .frame(maxWidth: .infinity, alignment: alignment)
            .frame(maxHeight: .infinity, alignment: alignment)
            .padding(insets)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(cardBackgroundColor)
            )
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

            Text(sanitizedTitle)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isInactive ? Color.secondary.opacity(0.8) : .primary)
                .multilineTextAlignment(.center)
                .lineLimit(3)

            if !sanitizedDetail.isEmpty {
                Text(sanitizedDetail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    private var hasAccessory: Bool { accessory != nil }
    private var hasPrimaryAction: Bool { primaryButtonTitle != nil && primaryAction != nil }
    private var hasPermissionRows: Bool { !permissionRows.isEmpty }
    private var hasExpandedBottomContent: Bool {
        displayMode == .expanded && (hasAccessory || hasPrimaryAction || hasPermissionRows)
    }

    @ViewBuilder
    private var bottomContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            if hasPermissionRows {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(permissionRows) { row in
                        OnboardingPermissionRow(accent: accent, model: row)
                    }
                }
                .padding(.top, 12)
            }

            if let accessory = accessory {
                accessory
            }

            if let label = primaryButtonTitle, let action = primaryAction {
                Button(label) { action() }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .tint(isActive ? accent : accent.opacity(0.45))
                    .disabled(disabled)
                    .frame(maxWidth: .infinity)
            }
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
                    .accessibilityLabel(Text("🟢Step \(index) completed"))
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
                    .accessibilityLabel(Text(isUnlocked ? "🟢Step \(index) active" : "🟢Step \(index) locked"))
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
        title.replacingOccurrences(of: "🟢", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var sanitizedDetail: String {
        detail.replacingOccurrences(of: "🟢", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
