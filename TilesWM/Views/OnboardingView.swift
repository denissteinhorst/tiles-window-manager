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
    // HUD for scaling indicator during resize
    @State private var showScaleHUD: Bool = false
    @State private var displayScale: CGFloat = 1.0
    @State private var hudHideWorkItem: DispatchWorkItem?
    @State private var hasInitializedHUDSize: Bool = false
    // Force content scale to a specific value temporarily (e.g., during restore)
    @State private var overrideScale: CGFloat? = nil
    // Defer clearing override until window reaches full size to avoid snapping
    @State private var pendingOverrideClear: Bool = false
    // Hide HUD and reset button until we've ensured full-size at startup
    @State private var suppressScaleUIUntilFullSize: Bool = true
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

            // Scale-to-fit container: keeps alignment/layout while shrinking when window is smaller
            GeometryReader { proxy in
                let baseWidth = Theme.Window.onboarding.width
                let baseHeight = Theme.Window.onboarding.height
                let sx = max(0.01, proxy.size.width / max(1, baseWidth))
                let sy = max(0.01, proxy.size.height / max(1, baseHeight))
                let computedScale = min(min(sx, sy), 1.0) // only scale down, never above 1
                let scale = overrideScale ?? computedScale

                ZStack {
                    if showCompletionScreen {
                        // Completion screen centers itself inside the base frame
                        completionView(accent: accent)
                    } else {
                        // Original onboarding content
                        onboardingContent(accent: accent)
                    }
                }
                // Lay out content at designed size, then scale uniformly and center in available space
                .frame(width: baseWidth, height: baseHeight, alignment: .center)
                .scaleEffect(scale, anchor: .center)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .center)
                // Initialize scale state on first layout and correct the window if needed
                .onAppear {
                    displayScale = overrideScale ?? computedScale
                    // If we start below 100%, bump to designed size without HUD flicker
                    if computedScale < 0.999 {
                        ensureWindowAtFullScaleIfNeeded()
                        overrideScale = 1.0
                        displayScale = 1.0
                        pendingOverrideClear = true
                        // Keep scale UI suppressed until we reach full size
                        suppressScaleUIUntilFullSize = true
                    } else {
                        suppressScaleUIUntilFullSize = false
                    }
                }
                // Track size changes to drive the resize HUD
                .onChange(of: proxy.size) { _, newSize in
                    // Update HUD state only when size changes (i.e., during live resize)
                    let baseWidth = Theme.Window.onboarding.width
                    let baseHeight = Theme.Window.onboarding.height
                    let sx = max(0.01, newSize.width / max(1, baseWidth))
                    let sy = max(0.01, newSize.height / max(1, baseHeight))
                    let newComputedScale = min(min(sx, sy), 1.0)
                    // If a restore is in progress, clear override elegantly:
                    // - allow the window to reach near-full size without a visual snap
                    // - but clear immediately if the user starts shrinking again
                    if pendingOverrideClear {
                        if newComputedScale >= 0.999 || newComputedScale < 0.9995 {
                            overrideScale = nil
                            pendingOverrideClear = false
                        }
                    }
                    displayScale = overrideScale ?? newComputedScale
                    if suppressScaleUIUntilFullSize && newComputedScale >= 0.999 {
                        suppressScaleUIUntilFullSize = false
                    }
                    // Skip showing HUD on the very first layout
                    if !hasInitializedHUDSize {
                        hasInitializedHUDSize = true
                        return
                    }
                    // Show HUD immediately
                    if !suppressScaleUIUntilFullSize {
                        if reduceMotion || disableAnimations {
                            showScaleHUD = true
                        } else {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                showScaleHUD = true
                            }
                        }
                    }
                    // Debounced hide after resize stops for a short period
                    hudHideWorkItem?.cancel()
                    let work = DispatchWorkItem { [reduceMotion, disableAnimations] in
                        if reduceMotion || disableAnimations {
                            showScaleHUD = false
                        } else {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                showScaleHUD = false
                            }
                        }
                    }
                    hudHideWorkItem = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
                }
            }

            // Centered scaling HUD overlay (not scaled with content)
            if suppressScaleUIUntilFullSize == false && showScaleHUD {
                scalingHUD(accent: isFocused ? colorStore.accentColor : .secondary)
                    .transition(.opacity)
            }

            // Top-right restore-size button (outside of scaled content)
            if suppressScaleUIUntilFullSize == false && displayScale < 0.999 {
                VStack {
                    HStack {
                        Spacer(minLength: 0)
                        Button(action: restoreWindowToDesignedSize) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(isFocused ? colorStore.accentColor : .secondary)
                                .frame(width: 26, height: 26)
                                .background(
                                    Circle()
                                        .fill(.regularMaterial)
                                )
                                .overlay(
                                    Circle()
                                        .stroke((isFocused ? colorStore.accentColor : .secondary).opacity(0.25), lineWidth: 0.8)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Restore window to designed size")
                        .accessibilityLabel(Text("Restore window size to designed size"))
                    }
                    .padding(.top, 5)
                    .padding(.trailing, 5)
                    Spacer(minLength: 0)
                }
                .allowsHitTesting(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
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

            // Ensure the window opens at 100% scale (no downscaling) without showing the HUD.
            ensureWindowAtFullScaleIfNeeded()
        }
        .onDisappear {
            if let monitor = escKeyMonitor {
                NSEvent.removeMonitor(monitor)
                escKeyMonitor = nil
            }
            hudHideWorkItem?.cancel()
            hudHideWorkItem = nil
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

    private func ensureWindowAtFullScaleIfNeeded() {
        let baseWidth = Theme.Window.onboarding.width
        let baseHeight = Theme.Window.onboarding.height

        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.title == Theme.Window.onboarding.title }) else {
            return
        }

        // If current content size is smaller than designed size, bump window to designed size.
        let currentContentRect = window.contentRect(forFrameRect: window.frame)
        if currentContentRect.size.width < baseWidth || currentContentRect.size.height < baseHeight {
            let targetContentSize = NSSize(width: baseWidth, height: baseHeight)
            let targetFrameSize = window.frameRect(forContentRect: NSRect(origin: .zero, size: targetContentSize)).size
            let center = NSPoint(x: window.frame.midX, y: window.frame.midY)
            let targetOrigin = NSPoint(x: center.x - targetFrameSize.width / 2, y: center.y - targetFrameSize.height / 2)
            let targetFrame = NSRect(origin: targetOrigin, size: targetFrameSize)

            // Force crisp content and prevent initial HUD/button flicker
            overrideScale = 1.0
            displayScale = 1.0
            pendingOverrideClear = true

            // Do not animate the initial correction
            window.setFrame(targetFrame, display: true, animate: false)

            // First geometry change will set hasInitializedHUDSize=true and skip HUD
        }
    }

    private func onboardingContent(accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 36) {
            heroHeader(accent: accent)
            quickStartStrip(accent: accent)
            footer
        }
        // Keep content width fixed to the designed onboarding width inside the scaler
        .frame(width: Theme.Window.onboarding.width, alignment: .topLeading)
    }

    // MARK: - Scaling HUD
    @ViewBuilder
    private func scalingHUD(accent: Color) -> some View {
        let percent = Int((displayScale * 100).rounded())
        HStack(spacing: 8) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 12, weight: .semibold))
            Text("\(percent)%")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(.regularMaterial)
        )
        .overlay(
            Capsule()
                .stroke(accent.opacity(0.25), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.18), radius: 18, x: 0, y: 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .allowsHitTesting(false)
    }

    private func completionView(accent: Color) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            // Center the card and the action button together as one block
            VStack(spacing: 0) {
                VStack(spacing: 20) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 52, weight: .semibold))
                    .foregroundStyle(accent)
                    .shadow(color: accent.opacity(0.35), radius: 16, x: 0, y: 12)

                Text("🟢You're all set. Time to make it yours.")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)

                Text("🟢Thanks for adding TilesWM to your toolkit. With the onboarding behind you, it's time to craft advanced profiles, tweak every setting, and experience the complete feature set to unlock TilesWM's full potential.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 4) {
                    Text("🟢If needed, help is just a tap away. Visit: ")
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
                .padding(24)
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

                // Place the action button directly below the card with fixed spacing
                Button("🟢Lets go!") {
                    globalStore.updateSuppressOnboarding(true)
                    onCloseRequested()
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .padding(.top, 36)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity.combined(with: .scale))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
                .opacity(0.35)
                .padding(.top, -16)
                .padding(.horizontal, 36)

            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $disableAnimations) {
                        Text("🟢Disable Animations & Effects")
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

                        Text("🟢Tap Settings ▸ General to revisit the onboarding whenever you want.")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 40)

                Spacer()

                Button("🟢Skip Onboarding") {
                    onCloseRequested()
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .padding(.trailing, 36)
            }
        }
        .padding(.bottom, 16)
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

    private func heroHeader(accent: Color) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("🟢Welcome to Tiles – Your New Window Manager")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .padding(.top, 28)
                    .padding(.leading, 36)

                Text("🟢This quick tour walks you through setting up TilesWM and mastering the essential controls.")
                    .font(.system(size: 14, weight: .light))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                    .padding(.leading, 36)

                languageSelector(accent: accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            appHeroIconView()
                .frame(width: 196, height: 196)
                .padding(20)
        }
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(accent.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: accent.opacity(0.12), radius: 18, x: 0, y: 12)
        .padding(.top, 9)
        .padding(.horizontal, 36)
        .padding(.bottom, -16)
    }

    @ViewBuilder
    private func languageSelector(accent: Color) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("🟢Pick a language to get started")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)

                Text("🟢You can change this anytime in Settings")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            selectBox(
                title: "🟢Language",
                items: Language.allCases,
                selectedItem: globalStore.global.language ?? .english
            ) { language in
                globalStore.updateLanguage(language)
            }
            .padding(.trailing, 18)
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(accent.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(accent.opacity(0.2), lineWidth: 0.5)
        )
        .padding(.leading, 34)
        .padding(.trailing, 30)
        .padding(.top, 26)
    }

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
            // Temporary: allow clicking the icon to trigger the completion view
            .onTapGesture {
                handleTileApplied(Notification(name: .windowTileApplied))
            }
            .onHoverShowPointer()
            // end Temporary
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

        return VStack(spacing: 0) {
            HStack(spacing: 0) {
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
                    // Only active once Accessibility permission (step 1) is granted
                    // Remains inactive after completion as well
                    isInactive: (!step1Complete) || step2Complete,
                    animationsDisabled: disableAnimations || !isFocused,
                    // Disable interactions until AX permission is granted or once completed
                    disabled: (!step1Complete) || step2Complete,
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
                    detail: "🟢Hold the utility key while dragging this onboarding window — release over a highlighted tile to snap it into place instantly.",
                    accent: accent,
                    isActive: isFocused && step2Complete && !step3Complete,
                    isComplete: step3Complete,
                    isInactive: !hasProfile,
                    animationsDisabled: disableAnimations || !isFocused,
                    disabled: false,
                    accessory: AnyView(
                        VStack(alignment: .leading, spacing: 2) {
                            Text("🟢Your Utility Key:")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)

                            UtilityKeyBadge(key: globalStore.global.utilityKey, forWhiteBackground: false)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ),
                    fixedHeight: quickStepHeight,
                    reportsHeight: true
                )
            }
            .padding(.horizontal, 11)
        }
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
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
        .padding(.horizontal, 36)

    }

    private func handleTileApplied(_ notification: Notification) {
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

    private func restoreWindowToDesignedSize() {
        let baseWidth = Theme.Window.onboarding.width
        let baseHeight = Theme.Window.onboarding.height
    // Restore exactly to the designed content size (no margins)
    let contentSize = NSSize(width: baseWidth, height: baseHeight)

        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.title == Theme.Window.onboarding.title }) else {
            return
        }

    // Compute a frame that keeps the window centered while changing size
        let currentFrame = window.frame
        let targetFrameSize = window.frameRect(forContentRect: NSRect(origin: .zero, size: contentSize)).size
        let center = NSPoint(x: currentFrame.midX, y: currentFrame.midY)
        let targetOrigin = NSPoint(x: center.x - targetFrameSize.width / 2, y: center.y - targetFrameSize.height / 2)
        let targetFrame = NSRect(origin: targetOrigin, size: targetFrameSize)

        let animate = !(reduceMotion || disableAnimations)
        window.setFrame(targetFrame, display: true, animate: animate)

        // Update local scale immediately to hide the restore button without waiting for layout
        overrideScale = 1.0
        displayScale = 1.0
        // Defer clearing until geometry reports we're at full size
        pendingOverrideClear = true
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
                        // Only render expensive blur effects when animations are enabled and focused
                        if isFocused && !disableAnimations {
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
        HStack(alignment: .top, spacing: 0) {
            stepBadge
            .padding(.leading, 12)
            .padding(.top, 12)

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
            .padding(12)
        }
        .background(
            Group {
                if isInactive {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(.clear)
                } else {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(.thinMaterial)
                }
            }
        )
        .overlay(
            ZStack {
                // Base subtle border - colorless and semi-transparent when inactive
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        isInactive
                            ? Color.primary.opacity(0.1)
                            : accent.opacity(colorScheme == .dark ? 0.22 : 0.16),
                        lineWidth: 1.2
                    )

                // Apple-like glow when active: only shown when animations are enabled
                if isActive && !animationsDisabled {
                    ZStack {
                        MagicGlow(cornerRadius: 22, color: accent)
                        RunningBorderGlow(cornerRadius: 22, color: accent)
                    }
                }
            }
        )
        .shadow(color: isActive ? accent.opacity(0.25) : Color.black.opacity(0.08), radius: isActive ? 20 : 12, x: 0, y: isActive ? 10 : 6)
        .opacity(isInactive ? 0.4 : (disabled ? 0.5 : 1.0))
        .allowsHitTesting(!disabled || primaryAction != nil)
        .padding(.vertical, 22)
        .padding(.horizontal, 11) // half of inter-item spacing to make gaps uniform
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

private struct UtilityKeyBadge: View {
    let key: UtilityKey
    var forWhiteBackground: Bool = false

    var body: some View {
        HStack(spacing: 12) {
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

#Preview("Onboarding") {
    // Create a preview-specific focus model that disables animations
    let focusModel = OnboardingFocusModel()

    return OnboardingView(
        focusModel: focusModel,
        onCloseRequested: { }
    )
    .onAppear {
        // Disable animations in preview for better performance
        GlobalStore.shared.updateAnimationsDisabled(true)
    }
}
