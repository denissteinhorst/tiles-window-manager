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
        VStack(alignment: .leading, spacing: 20) {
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

    // removed: dynamic hero step tracking
    // Removed dynamic hero step tracking (replaced by static app icon)

    private func heroHeader(accent: Color) -> some View {
        HStack(alignment: .top, spacing: 32) {
            VStack(alignment: .leading, spacing: 0) {
                // Title - aligned to top of icon
                Text("🟢Welcome to TilesWM")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .alignmentGuide(.top) { d in d[.top] }

                Spacer()
                    .frame(height: 16)

                // Subtitle
                Text("🟢The Window Manager built around You. - The Way You Work. Effortless.")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(1.5)

                Spacer(minLength: 16)

                // Language selector - aligned to bottom of icon
                languageSelector(accent: accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 180) // Match icon height exactly

            // App icon
            appHeroIconView()
                .frame(width: 180, height: 180)
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(accent.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: accent.opacity(0.12), radius: 18, x: 0, y: 12)
    }

    @ViewBuilder
    private func languageSelector(accent: Color) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("🟢Pick a language to get started")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)

                Text("🟢You can change this anytime in Settings")
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            selectBox(
                title: "🟢Language",
                items: Language.allCases,
                selectedItem: globalStore.global.language ?? .english
            ) { language in
                globalStore.updateLanguage(language)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(accent.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(accent.opacity(0.2), lineWidth: 0.5)
        )
    }

    // App icon helper for hero area (inline to ensure scope)
    @ViewBuilder
    private func appHeroIconView() -> some View {
        let icon: NSImage = NSImage(named: "TilesWmAppIcon")
            ?? NSApplication.shared.applicationIconImage
            ?? NSImage(size: NSSize(width: 256, height: 256))

        Image(nsImage: icon)
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
    }






























    // Removed hero helper visuals and step-specific content (replaced by static app icon)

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

        return VStack(spacing: 0) {
            HStack(spacing: 18) {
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
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(accent.opacity(0.18), lineWidth: 1.5)
        )
        .shadow(color: accent.opacity(0.14), radius: 24, x: 0, y: 14)
        .shadow(color: Color.black.opacity(0.12), radius: 32, x: 0, y: 18)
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
        HStack(alignment: .top, spacing: 16) {
            stepBadge

            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.system(size: 15, weight: .bold))

                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)

                if hasBottomContent {
                    Spacer(minLength: 0)
                    bottomContent
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(
            Group {
                if isInactive {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(.clear)
                } else {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(.thinMaterial)
                }
            }
        )
        .overlay(
            ZStack {
                // Base subtle border - colorless and semi-transparent when inactive
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(
                        isInactive
                            ? Color.primary.opacity(0.1)
                            : accent.opacity(colorScheme == .dark ? 0.22 : 0.16),
                        lineWidth: 1.2
                    )

                // Apple-like glow when active: animated "magic" glow by default, static glow if animations disabled
                if isActive {
                    if animationsDisabled {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(accent.opacity(0.7), lineWidth: 2.5)
                            .shadow(color: accent.opacity(0.55), radius: 16)
                            .shadow(color: accent.opacity(0.30), radius: 28)
                            .padding(-3)
                    } else {
                        ZStack {
                            MagicGlow(cornerRadius: 20, color: accent)
                            RunningBorderGlow(cornerRadius: 20, color: accent)
                        }
                    }
                }
            }
        )
        .shadow(color: isActive ? accent.opacity(0.25) : Color.black.opacity(0.08), radius: isActive ? 20 : 12, x: 0, y: isActive ? 10 : 6)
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
                .shadow(color: accent.opacity(0.5), radius: 10, x: 0, y: 8)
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

// Removed top-level AppHeroIcon; using inline helper within OnboardingView instead
