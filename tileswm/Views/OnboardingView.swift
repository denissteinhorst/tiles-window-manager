import SwiftUI
import Combine
import AppKit

struct OnboardingView: View {
    @ObservedObject private var globalStore = GlobalStore.shared
    @ObservedObject private var colorStore = ColorStore.shared
    @ObservedObject private var profileStore = ProfileStore.shared
    @ObservedObject private var focusModel: OnboardingFocusModel
    private let onCloseRequested: () -> Void

    @State private var doNotShowAgain: Bool
    @State private var step3Completed: Bool = false
    @State private var disableAnimations: Bool = GlobalStore.shared.animationsDisabled
    @State private var showCompletionScreen: Bool = false
    @State private var quickStepHeight: CGFloat?
    @State private var escKeyMonitor: Any?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(focusModel: OnboardingFocusModel, onCloseRequested: @escaping () -> Void) {
        self.focusModel = focusModel
        self.onCloseRequested = onCloseRequested
        _doNotShowAgain = State(initialValue: GlobalStore.shared.suppressOnboarding)
    }

    var body: some View {
    let isFocused = focusModel.isFocused
    let accent = isFocused ? colorStore.accentColor : Color.secondary.opacity(0.6)

        return ZStack {
            backgroundLayer(accent: colorStore.accentColor, isFocused: isFocused)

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
            minHeight: 580,
            idealHeight: 680,
            maxHeight: .infinity,
            alignment: .top
        )
        .accentColor(isFocused ? colorStore.accentColor : .secondary)
        .tint(isFocused ? colorStore.accentColor : .secondary)
        .onAppear {
            // Install ESC key handler to close the onboarding window
            if escKeyMonitor == nil {
                escKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    // ESC keyCode = 53
                    if event.keyCode == 53 {
                        // Only handle ESC if the onboarding window is the key window
                        if let keyWindow = NSApp.keyWindow,
                           keyWindow.title == Theme.Window.onboarding.title {
                            onCloseRequested()
                            return nil // consume the event
                        }
                    }
                    return event
                }
            }
        }
        .onDisappear {
            if let monitor = escKeyMonitor {
                NSEvent.removeMonitor(monitor)
                escKeyMonitor = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .windowTileApplied)) { notification in
            handleTileApplied(notification)
        }
        // Do not auto-disable based on Reduce Motion to honor the user's explicit checkbox choice
        .animation(isFocused ? .default : nil, value: isFocused)
        .transaction { tx in
            if !isFocused { tx.disablesAnimations = true }
        }
        .onReceive(globalStore.$animationsDisabled) { newValue in
            if newValue != disableAnimations { disableAnimations = newValue }
        }
    }

    private func onboardingContent(accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            heroHeader(accent: accent)

            quickStartStrip(accent: accent)

            footer
        }
        .padding(.horizontal, 36)
        // Raise hero section closer to the top
        .padding(.top, 10)
        .padding(.bottom, 28)
        .frame(maxWidth: 1024, alignment: .topLeading)
    }

    private func completionView(accent: Color) -> some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 20) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 52, weight: .semibold))
                    .foregroundStyle(accent)
                    .shadow(color: accent.opacity(0.35), radius: 16, x: 0, y: 12)

                Text("🟢You're all set. Time to make it yours.")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)

                Text("🟢Thanks for adding TilesWM to your toolkit. With onboarding behind you, it's time to craft advanced profiles, tweak every setting, and experience the complete feature set to unlock TilesWM's full potential.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 50)

                HStack(spacing: 4) {
                    Text("🟢Help is just a tap away. Visit")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)

                    if let url = URL(string: "https://www.tileswm.app") {
                        Link("🟢www.tileswm.app", destination: url)
                            .font(.system(size: 13, weight: .semibold))
                            .tint(accent)
                    }

                    Text("🟢for tutorials, FAQs, and expert support.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 48)
            .padding(.horizontal, 60)
            .frame(maxWidth: 720)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(accent.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: accent.opacity(0.22), radius: 30, x: 0, y: 22)
            .frame(maxWidth: .infinity)

            Spacer()

            Button("🟢Finish Onboarding") {
                globalStore.updateSuppressOnboarding(true)
                onCloseRequested()
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .padding(.bottom, 48)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 48)
        .transition(.opacity.combined(with: .scale))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
                .opacity(0.35)

            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $disableAnimations) {
                        Text("🟢Disable Animations")
                    }
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .onChange(of: disableAnimations) { _, newValue in
                        GlobalStore.shared.updateAnimationsDisabled(newValue)
                    }

                    HStack(alignment: .center, spacing: 10) {
                        suppressOnboardingToggle

                        Text("|")
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 3)

                        Text("🟢Tap Settings ▸ General to revisit the onboarding whenever you want.")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                Button("🟢Skip Onboarding") {
                    onCloseRequested()
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 16)
        }
    }

    private var suppressOnboardingToggle: some View {
        Toggle(isOn: $doNotShowAgain) {
            Text("🟢Do not show again.")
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

    private var currentOnboardingStep: Int {
        let hasPerm = globalStore.global.hasAccessibilityPerm
        let hasProfileWithTiles = profileStore.profiles.contains { profile in
            profile.monitors.contains { monitor in
                !monitor.tiles.isEmpty
            }
        }

        if !hasPerm { return 1 }
        if !hasProfileWithTiles { return 2 }
        if !step3Completed { return 3 }
        return 4 // All done
    }

    private func heroHeader(accent: Color) -> some View {
        HStack(alignment: .center, spacing: 36) {
            VStack(alignment: .leading, spacing: 14) {
                Text("🟢Welcome to TilesWM")
                    .font(.system(size: 32, weight: .bold, design: .rounded))

                Text("🟢The ultimate window manager for power users. Drag with ease, resize instantly and position windows precisely where they belong. Enjoy fully personalizable layouts, unlimited profiles for any workflow, and seamless multi-monitor support.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)

                heroHighlights(accent: accent)
                    .padding(.top, 10)
            }

            Spacer(minLength: 0)

            heroVisual(accent: accent, currentStep: currentOnboardingStep)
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
    private func heroVisual(accent: Color, currentStep: Int) -> some View {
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
                // Dynamic icon based on current step
                Image(systemName: heroIcon(for: currentStep))
                    .font(.system(size: 48, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.25), radius: 12, x: 0, y: 8)

                // Dynamic title based on current step
                Text(heroTitle(for: currentStep))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))

                Capsule(style: .continuous)
                    .fill(.white.opacity(0.25))
                    .frame(width: 140, height: 2)

                // Dynamic content based on current step
                heroContent(for: currentStep)
            }
            .padding(24)
        }
        .shadow(color: accent.opacity(0.35), radius: 30, x: 0, y: 24)
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 1.2)
        )
    }

    private func heroIcon(for step: Int) -> String {
        switch step {
        case 1:
            return "hand.raised.fill"
        case 2:
            return "rectangle.3.group"
        case 3:
            return "cursorarrow.click.2"
        default:
            return "checkmark.circle.fill"
        }
    }

    private func heroTitle(for step: Int) -> String {
        switch step {
        case 1:
            return "🟢Grant Accessibility"
        case 2:
            return "🟢First Profile & Tile"
        case 3:
            return "🟢Try it out"
        default:
            return "🟢All Set!"
        }
    }

    @ViewBuilder
    private func heroContent(for step: Int) -> some View {
        switch step {
        case 1:
            // Step 1: Focus on accessibility permission
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "gearshape.2")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 20, alignment: .center)

                    Text("🟢System Settings")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "lock.open")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 20, alignment: .center)

                    Text("🟢Privacy & Security")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "accessibility")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 20, alignment: .center)

                    Text("🟢Enable TilesWM")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }

        case 2:
            // Step 2: Focus on profile creation methods
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "wand.and.sparkles")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 20, alignment: .center)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("🟢Auto-map current windows")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))

                        HStack(spacing: 4) {
                            Image(systemName: "square.stack.3d.up")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.6))
                                .frame(width: 12, alignment: .center)

                            Text("Creates tiles from windows")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        .padding(.leading, 4)
                    }
                }

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "hand.draw")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 20, alignment: .center)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("🟢Design from scratch")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))

                        HStack(spacing: 4) {
                            Image(systemName: "arrow.turn.down.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.6))
                                .frame(width: 12, alignment: .center)

                            Text("🟢Guided in this onboarding")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        .padding(.leading, 4)
                    }
                }
            }

        case 3:
            // Step 3: Focus on using the utility key
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "hand.point.up.left")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 20, alignment: .center)

                    Text("🟢Drag any window")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 20, alignment: .center)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("🟢Hold Utility Key")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))

                        UtilityKeyBadge(key: globalStore.global.utilityKey, forWhiteBackground: true)
                            .padding(.top, 2)
                    }
                }

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "square.dashed")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 20, alignment: .center)

                    Text("🟢Drop into highlighted tile")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }

        default:
            // Completion state
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)

                    Text("🟢Ready to use")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
        }
    }

    @ViewBuilder
    private func featureBadges(accent: Color) -> some View {
        featureBadge(title: "🟢Layouts you can fully personalize", systemImage: "rectangle.split.3x3", accent: accent)
        featureBadge(title: "🟢As many profiles as you need", systemImage: "square.stack.3d.up", accent: accent)
        featureBadge(title: "🟢Full support for Multi-monitor rigs", systemImage: "display.2", accent: accent)
    }

    private func featureBadge(title: String, systemImage: String, accent: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 16, alignment: .center)

            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.primary)
        }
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
        let hasProfileWithTiles = profileStore.profiles.contains { profile in
            profile.monitors.contains { monitor in
                !monitor.tiles.isEmpty
            }
        }
        let step1Complete = hasPerm
        let step2Complete = hasProfileWithTiles
        let step3Complete = step3Completed
        let isFocused = focusModel.isFocused

        return HStack(spacing: 18) {
            // Step 1 — Accessibility permission
            QuickStepItem(
                index: 1,
                title: "🟢Grant Accessibility",
                detail: "🟢TilesWM requires Accessibility permission to manage window placement.",
                accent: accent,
                isActive: isFocused && !step1Complete,
                isComplete: step1Complete,
                isInactive: step1Complete,
                animationsDisabled: disableAnimations || !isFocused,
                disabled: step1Complete,
                primaryButtonTitle: "🟢Open Settings",
                primaryAction: {
                    AccessibilityHelper.shared.requestAccessibilityPermissionAndOpenSettings()
                },
                fixedHeight: quickStepHeight,
                reportsHeight: true
            )

            // Step 2 — First Profile & Tile
            QuickStepItem(
                index: 2,
                title: "🟢First Profile & Tile",
                detail: "🟢Tell TilesWM where windows belong. Proceed and let the on-screen guide show you how.",
                accent: accent,
                isActive: isFocused && step1Complete && !step2Complete,
                isComplete: step2Complete,
                isInactive: step2Complete,
                animationsDisabled: disableAnimations || !isFocused,
                disabled: step2Complete,
                primaryButtonTitle: "🟢Open Profiles",
                primaryAction: {
                    do {
                        try SettingsViewController.shared.showWindow(initialTab: .profiles)
                    } catch {
                        // Best-effort: ensure Settings window shows Profiles tab if already open
                        SettingsViewController.shared.ensureTab(.profiles)
                    }
                },
                fixedHeight: quickStepHeight,
                reportsHeight: true
            )

            // Step 3 — Completed the basics
            QuickStepItem(
                index: 3,
                title: "🟢Try it out",
                detail: "🟢Hold Utility while dragging a window — release the Mouse on a tile and it snaps instantly.",
                accent: accent,
                isActive: isFocused && step2Complete && !step3Complete,
                isComplete: step3Complete,
                isInactive: !hasProfile,
                animationsDisabled: disableAnimations || !isFocused,
                disabled: false,
                accessory: AnyView(
                    HStack(spacing: 4) {
                        Text("🟢Utility Key:")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)

                        UtilityKeyBadge(key: globalStore.global.utilityKey, forWhiteBackground: false)
                    }
                ),
                fixedHeight: quickStepHeight,
                reportsHeight: true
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
        .onPreferenceChange(QuickStepHeightKey.self) { newHeight in
            guard newHeight > 0 else { return }
            if newHeight > (quickStepHeight ?? 0) {
                quickStepHeight = newHeight
            }
        }
    }

    private func handleTileApplied(_ notification: Notification) {
        // Mark step 3 as complete whenever ANY window gets tiled
        // This allows users to test the tiling feature with any window
        step3Completed = true

        guard !showCompletionScreen else { return }

    let effectiveDisable = disableAnimations || !focusModel.isFocused
        if effectiveDisable {
            showCompletionScreen = true
        } else {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.82, blendDuration: 0.2)) {
                showCompletionScreen = true
            }
        }
    }



    private func backgroundLayer(accent: Color, isFocused: Bool) -> some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let height = max(proxy.size.height, 1)

            let gradient: LinearGradient = isFocused
                ? LinearGradient(colors: [Color(nsColor: .windowBackgroundColor), accent.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)
                : LinearGradient(colors: [Color(nsColor: .windowBackgroundColor), Color(nsColor: .windowBackgroundColor)], startPoint: .topLeading, endPoint: .bottomTrailing)

            gradient
                .overlay(
                    ZStack {
                        if isFocused {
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
    var isInactive: Bool = false
    var animationsDisabled: Bool = false
    var disabled: Bool = false
    var primaryButtonTitle: String? = nil
    var primaryAction: (() -> Void)? = nil
    var accessory: AnyView? = nil
    var fixedHeight: CGFloat? = nil
    var reportsHeight: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if let fixedHeight {
                measuredContent
                    .frame(height: fixedHeight, alignment: .top)
            } else {
                measuredContent
            }
        }
    }

    private var measuredContent: some View {
        content
            .background(heightReporter)
    }

    private var content: some View {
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

                if hasBottomContent {
                    Spacer(minLength: 0)
                    bottomContent
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            Group {
                if isInactive {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(.clear)
                } else {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(.thinMaterial)
                }
            }
        )
        .overlay(
            ZStack {
                // Base subtle border - colorless and semi-transparent when inactive
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        isInactive
                            ? Color.primary.opacity(0.1)
                            : accent.opacity(colorScheme == .dark ? 0.18 : 0.12),
                        lineWidth: 0.8
                    )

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
        .opacity(isInactive ? 0.4 : (disabled ? 0.5 : 1.0))
        .allowsHitTesting(!disabled || primaryAction != nil)
    }

    @ViewBuilder
    private var heightReporter: some View {
        if reportsHeight {
            GeometryReader { proxy in
                Color.clear
                    .preference(key: QuickStepHeightKey.self, value: proxy.size.height)
            }
        } else {
            Color.clear
        }
    }

    private var hasAccessory: Bool { accessory != nil }
    private var hasPrimaryAction: Bool { primaryButtonTitle != nil && primaryAction != nil }
    private var hasBottomContent: Bool { hasAccessory || hasPrimaryAction }

    @ViewBuilder
    private var bottomContent: some View {
        VStack(alignment: .leading, spacing: 8) {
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
            }
        }
        .padding(.top, 6)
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
                .accessibilityLabel(Text("🟢Step \(index) completed"))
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
                .accessibilityLabel(Text("🟢Step \(index) active"))
        }
    }
}

// Animated Apple-like magic glow used for the active step
// Animated Apple-like magic glow used for the active step
// Uses shared glow components defined in Views/Components/GlowEffects.swift

private struct UtilityKeyBadge: View {
    let key: UtilityKey
    var forWhiteBackground: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(keyTokens, id: \.self) { token in
                KeyboardKeycap(label: token, forWhiteBackground: forWhiteBackground)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Utility key " + keyTokens.joined(separator: " ")))
    }

    private var keyTokens: [String] {
        // Use naming from the model directly
        return [key.displayName]
    }
}

private struct KeyboardKeycap: View {
    let label: String
    var forWhiteBackground: Bool = false

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(forWhiteBackground ? AnyShapeStyle(Color.white.opacity(0.25)) : AnyShapeStyle(.thinMaterial))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(forWhiteBackground ? Color.white.opacity(0.4) : Color.primary.opacity(0.14), lineWidth: 0.6)
                    )
            )
            .foregroundStyle(forWhiteBackground ? .white : .primary)
    }
}
