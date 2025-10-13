import SwiftUI
import Combine
import AppKit

struct OnboardingView: View {
    @ObservedObject private var globalStore = GlobalStore.shared
    @ObservedObject private var colorStore = ColorStore.shared
    @ObservedObject private var profileStore = ProfileStore.shared
    private let onCloseRequested: () -> Void

    @State private var doNotShowAgain: Bool
    @State private var step3Completed: Bool = false
    @State private var disableAnimations: Bool = false
    @State private var showCompletionScreen: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(onCloseRequested: @escaping () -> Void) {
        self.onCloseRequested = onCloseRequested
        _doNotShowAgain = State(initialValue: GlobalStore.shared.suppressOnboarding)
    }

    var body: some View {
        let accent = colorStore.accentColor

        return ZStack {
            backgroundLayer(accent: accent)

            if showCompletionScreen {
                completionView(accent: accent)
            } else {
                onboardingContent(accent: accent)
            }
        }
        .frame(
            minWidth: 920,
            idealWidth: 1024,
            maxWidth: .infinity,
            minHeight: 564,
            idealHeight: 680,
            maxHeight: .infinity,
            alignment: .top
        )
        .accentColor(accent)
        .tint(accent)
        .onReceive(NotificationCenter.default.publisher(for: .windowTileApplied)) { notification in
            handleTileApplied(notification)
        }
        // Do not auto-disable based on Reduce Motion to honor the user's explicit checkbox choice
    }

    private func onboardingContent(accent: Color) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 24) {
                heroHeader(accent: accent)

                quickStartStrip(accent: accent)

                footer
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 28)
            .frame(maxWidth: 1024, alignment: .topLeading)
        }
    }

    private func completionView(accent: Color) -> some View {
        VStack(spacing: 36) {
            Spacer(minLength: 48)

            VStack(spacing: 20) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 52, weight: .semibold))
                    .foregroundStyle(accent)
                    .shadow(color: accent.opacity(0.35), radius: 16, x: 0, y: 12)

                Text("You're all set.")
                    .font(.system(size: 34, weight: .bold, design: .rounded))

                Text("Thank you for purchasing TilesWM. Your workspace is ready to adapt to every flow.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .padding(.horizontal, 8)

                Text("For any questions, visit us at:")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)

                if let url = URL(string: "https://www.tileswm.app") {
                    Link("tileswm.app", destination: url)
                        .font(.system(size: 13, weight: .semibold))
                        .tint(accent)
                }
            }
            .padding(.vertical, 36)
            .padding(.horizontal, 40)
            .frame(maxWidth: 520)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(accent.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: accent.opacity(0.22), radius: 30, x: 0, y: 22)

            VStack(alignment: .leading, spacing: 12) {
                suppressOnboardingToggle

                Text("You can revisit onboarding from Settings ▸ General whenever you’d like.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: 520, alignment: .leading)

            Button("Close Window") {
                onCloseRequested()
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)

            Spacer(minLength: 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 36)
        .padding(.vertical, 48)
        .transition(.opacity.combined(with: .scale))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
                .opacity(0.35)

            HStack(alignment: .center, spacing: 16) {
                HStack(alignment: .center, spacing: 8) {
                    suppressOnboardingToggle

                    Text("|")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)

                    Toggle(isOn: $disableAnimations) {
                        Text("Disable animations")
                    }
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                }

                Text("You can reopen the onboarding from Settings ▸ General at any time.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)

                Spacer()

                Button("Get Started") {
                    onCloseRequested()
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var suppressOnboardingToggle: some View {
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
        .padding(24)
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
        let hasProfile = !profileStore.profiles.isEmpty
        let step1Complete = hasPerm
        let step2Complete = hasProfile
        let step3Complete = step3Completed

        return HStack(spacing: 18) {
            // Step 1 — Accessibility permission
            QuickStepItem(
                index: 1,
                title: step1Complete ? "Manage access" : "Grant access",
                detail: step1Complete ? "Open System Settings ▸ Privacy ▸ Accessibility." : "Enable accessibility so TilesWM can guide your windows.",
                accent: accent,
                isActive: !step1Complete,
                isComplete: step1Complete,
                animationsDisabled: disableAnimations,
                disabled: false,
                primaryButtonTitle: step1Complete ? "Open Settings" : "Grant Access",
                primaryAction: {
                    if step1Complete {
                        AccessibilityHelper.shared.openAccessibilitySettingsPane()
                    } else {
                        AccessibilityHelper.shared.requestAccessibilityPermissionAndOpenSettings()
                    }
                }
            )

            // Step 2 — Create first profile
            QuickStepItem(
                index: 2,
                title: "Add your first profile",
                detail: "Choose a preset or start from a clean canvas in Profiles.",
                accent: accent,
                isActive: step1Complete && !step2Complete,
                isComplete: step2Complete,
                animationsDisabled: disableAnimations,
                disabled: !step1Complete,
                primaryButtonTitle: step2Complete ? nil : "Add your first profile",
                primaryAction: {
                    do {
                        try SettingsViewController.shared.showWindow(initialTab: .profiles)
                    } catch {
                        // Best-effort: ensure Settings window shows Profiles tab if already open
                        SettingsViewController.shared.ensureTab(.profiles)
                    }
                }
            )

            // Step 3 — Try a tile via drag + utility key
            QuickStepItem(
                index: 3,
                title: "Tile this onboarding window",
                detail: "Drag this onboarding window, press and hold the key below, then drop it into a highlighted tile.",
                accent: accent,
                isActive: step2Complete && !step3Complete,
                isComplete: step3Complete,
                animationsDisabled: disableAnimations,
                disabled: !step2Complete,
                accessory: AnyView(UtilityKeyBadge(key: globalStore.global.utilityKey))
            )
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 18)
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

    private func handleTileApplied(_ notification: Notification) {
        if let info = notification.userInfo {
            let windowTitle = info[WindowTileAppliedUserInfoKey.windowTitle] as? String
            let postedBundle = info[WindowTileAppliedUserInfoKey.bundleIdentifier] as? String
            let ownBundle = Bundle.main.bundleIdentifier
            let bundleMatches = (postedBundle == nil && ownBundle == nil) || (postedBundle != nil && postedBundle == ownBundle)

            if windowTitle == Theme.Window.onboarding.title && (bundleMatches || postedBundle == nil) {
                step3Completed = true
            }
        }

        guard !showCompletionScreen else { return }

        if disableAnimations {
            showCompletionScreen = true
        } else {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.82, blendDuration: 0.2)) {
                showCompletionScreen = true
            }
        }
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
    var isActive: Bool = false
    var isComplete: Bool = false
    var animationsDisabled: Bool = false
    var disabled: Bool = false
    var primaryButtonTitle: String? = nil
    var primaryAction: (() -> Void)? = nil
    var accessory: AnyView? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            stepBadge

            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))

                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(1.5)

                if let accessory = accessory {
                    accessory
                        .padding(.top, 4)
                }

                if let label = primaryButtonTitle, let action = primaryAction {
                    Button(label) { action() }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                        .tint(isActive ? accent : accent.opacity(0.45))
                        .padding(.top, 2)
                        .disabled(disabled)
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
            ZStack {
                // Base subtle border
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(accent.opacity(colorScheme == .dark ? 0.18 : 0.12), lineWidth: 0.8)

                // Apple-like glow when active: animated "magic" glow by default, static glow if animations disabled
                if isActive {
                    if animationsDisabled {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(accent.opacity(0.7), lineWidth: 2)
                            .shadow(color: accent.opacity(0.55), radius: 16)
                            .shadow(color: accent.opacity(0.30), radius: 28)
                            .padding(-3)
                    } else {
                        ZStack {
                            MagicGlow(cornerRadius: 18, color: accent)
                            RunningBorderGlow(cornerRadius: 18, color: accent)
                        }
                    }
                }
            }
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

    @ViewBuilder
    private var stepBadge: some View {
        if isComplete {
            Image(systemName: "checkmark")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(Color.green)
                )
                .shadow(color: Color.green.opacity(0.45), radius: 8, x: 0, y: 6)
                .accessibilityLabel(Text("Step \(index) completed"))
        } else {
            Text("\(index)")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(stepGradient)
                )
                .shadow(color: accent.opacity(0.45), radius: 8, x: 0, y: 6)
                .accessibilityLabel(Text("Step \(index) active"))
        }
    }
}

// Animated Apple-like magic glow used for the active step
private struct MagicGlow: View {
    let cornerRadius: CGFloat
    let color: Color
    @State private var animate: Bool = false

    var body: some View {
        let progress = animate ? 1.0 : 0.0
        return ZStack {
            // Base stroke (matches box radius exactly)
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(color.opacity(0.85), lineWidth: 1.2)

            // Inner soft glow
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(color.opacity(0.45 + 0.40 * progress), lineWidth: 3)
                .blur(radius: 7 + 8 * progress)
                .blendMode(.plusLighter)

            // Outer halo
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(color.opacity(0.26 + 0.36 * progress), lineWidth: 6)
                .blur(radius: 14 + 15 * progress)
                .blendMode(.plusLighter)
        }
        .compositingGroup()
        .onAppear { animate = true }
        .onDisappear { animate = false }
        .animation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true), value: animate)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// Running highlight that travels around the border
private struct RunningBorderGlow: View {
    let cornerRadius: CGFloat
    let color: Color
    @State private var phase: CGFloat = 0

    var body: some View {
        // Dotted stroke achieved via very short dash length and round caps
    let dotLength: CGFloat = 0.001   // effectively a point, rendered as a round cap "dot"
    let gapLength: CGFloat = 4       // tighter spacing between dots for near-continuous train
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .stroke(
                color.opacity(0.95),
                style: StrokeStyle(
                    lineWidth: 2.0,     // smaller dots via thinner stroke
                    lineCap: .round,
                    dash: [dotLength, gapLength],
                    dashPhase: phase
                )
            )
            .shadow(color: color.opacity(0.45), radius: 8)
            .shadow(color: color.opacity(0.25), radius: 16)
            .blendMode(.plusLighter)
            .onAppear {
                // Move the dot train around the path continuously (slower and smoother)
                withAnimation(.linear(duration: 3.0).repeatForever(autoreverses: false)) {
                    phase = -(dotLength + gapLength) * 8 // fewer steps per cycle for calmer motion
                }
            }
            .onDisappear { phase = 0 }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct UtilityKeyBadge: View {
    let key: UtilityKey

    var body: some View {
        HStack(spacing: 6) {
            ForEach(keyTokens, id: \.self) { token in
                KeyboardKeycap(label: token)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(keyTokens.joined(separator: " ")))
    }

    private var keyTokens: [String] {
        switch key {
        case .leftShift:
            return ["⇧", "Left Shift"]
        case .rightShift:
            return ["⇧", "Right Shift"]
        case .leftControl:
            return ["⌃", "Left Control"]
        case .rightControl:
            return ["⌃", "Right Control"]
        case .leftOption:
            return ["⌥", "Left Option"]
        case .rightOption:
            return ["⌥", "Right Option"]
        case .leftCommand:
            return ["⌘", "Left Command"]
        case .rightCommand:
            return ["⌘", "Right Command"]
        case .fn:
            return ["fn"]
        case .rightMouseButton:
            return ["Mouse Button 2"]
        case .centerMouseButton:
            return ["Mouse Button 3"]
        case .mouseButton4:
            return ["Mouse Button 4"]
        case .mouseButton5:
            return ["Mouse Button 5"]
        }
    }
}

private struct KeyboardKeycap: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(.thinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color.primary.opacity(0.14), lineWidth: 0.6)
                    )
            )
            .foregroundStyle(.primary)
    }
}
