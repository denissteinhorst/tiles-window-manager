import SwiftUI
import Combine
import AppKit
import UserNotifications

struct OnboardingView: View {
    @ObservedObject private var globalStore = GlobalStore.shared
    @ObservedObject private var colorStore = ColorStore.shared
    @ObservedObject private var profileStore = ProfileStore.shared
    @ObservedObject private var focusModel: OnboardingFocusModel
    private let onCloseRequested: () -> Void
    private let autostartService = AutostartService.shared
    private let notificationService = NotificationService.shared

    @State private var doNotShowAgain: Bool
    @State private var step3Completed: Bool = false
    @State private var disableAnimations: Bool = GlobalStore.shared.animationsDisabled
    @State private var showCompletionScreen: Bool = false
    @State private var escKeyMonitor: Any?
    // HUD for scaling indicator during resize
    @State private var showScaleHUD: Bool = false
    @State private var displayScale: CGFloat = 1.0
    @State private var hudHideWorkItem: DispatchWorkItem?
    @State private var hasInitializedHUDSize: Bool = false
    @State private var autostartState: AutostartService.State = AutostartService.shared.state
    @State private var notificationStatus: UNAuthorizationStatus? = NotificationService.shared.authorizationStatus
    @State private var autostartSkipped: Bool = false
    @State private var notificationsSkipped: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private enum PermissionStatus {
        case pending
        case complete
        case skipped
    }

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
                let scale = computedScale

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
                    displayScale = computedScale
                }
                // Track size changes to drive the resize HUD
                .onChange(of: proxy.size) { _, newSize in
                    // Update HUD state only when size changes (i.e., during live resize)
                    let baseWidth = Theme.Window.onboarding.width
                    let baseHeight = Theme.Window.onboarding.height
                    let sx = max(0.01, newSize.width / max(1, baseWidth))
                    let sy = max(0.01, newSize.height / max(1, baseHeight))
                    let newComputedScale = min(min(sx, sy), 1.0)
                    displayScale = newComputedScale
                    // Skip showing HUD on the very first layout
                    if !hasInitializedHUDSize {
                        hasInitializedHUDSize = true
                        return
                    }
                    // Show HUD immediately
                    if reduceMotion || disableAnimations {
                        showScaleHUD = true
                    } else {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showScaleHUD = true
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
            if showScaleHUD {
                scalingHUD(accent: isFocused ? colorStore.accentColor : .secondary)
                    .transition(.opacity)
            }

            // Restore-size button removed per request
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

            // Window sizing handled in controller; no additional forcing here.
            autostartService.refreshStatus()
            notificationService.refreshAuthorizationStatus()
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
        .onReceive(autostartService.statePublisher.receive(on: RunLoop.main)) { newState in
            autostartState = newState
            if newState == .enabled {
                autostartSkipped = false
            }
        }
        .onReceive(notificationService.authorizationStatusPublisher.receive(on: RunLoop.main)) { status in
            notificationStatus = status
            if case .some(.authorized) = status {
                notificationsSkipped = false
            }
            if case .some(.provisional) = status {
                notificationsSkipped = false
            }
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

    // Window sizing/scale is managed by the controller; no additional forcing here.

    private func onboardingContent(accent: Color) -> some View {
        let heroToQuickStartSpacing: CGFloat = 12

        return VStack(alignment: .leading, spacing: heroToQuickStartSpacing) {
            heroHeader(accent: accent)
            quickStartStrip(accent: accent)
            footer
        }
        // Keep content width fixed to the designed onboarding width inside the scaler
        .frame(width: Theme.Window.onboarding.width, alignment: .topLeading)
    }

    private var accessibilityGranted: Bool { globalStore.global.hasAccessibilityPerm }

    private var autostartRequirementMet: Bool {
        if autostartSkipped { return true }
        return autostartState == .enabled
    }

    private var notificationsReady: Bool {
        if notificationsSkipped { return true }
        guard let status = notificationStatus else { return false }
        switch status {
        case .authorized, .provisional:
            return true
        default:
            return false
        }
    }

    private var coreSetupComplete: Bool {
        accessibilityGranted && autostartRequirementMet && notificationsReady
    }

    private var autostartPendingText: String {
        switch autostartState {
        case .requiresApproval:
            return "🟢Approve Autostart in Login Items"
        case .unavailable:
            return "🟢Autostart unavailable on this macOS version"
        default:
            return "🟢Enable Autostart"
        }
    }

    private var autostartButtonTitle: String {
        switch autostartState {
        case .requiresApproval:
            return "🟢Open Login Items"
        case .enabled:
            return "🟢Autostart Enabled"
        case .unavailable:
            return "🟢Autostart Unavailable"
        default:
            return "🟢Enable Autostart"
        }
    }

    private var autostartSkippedText: String {
        "🟢Autostart skipped (enable later in Settings)"
    }

    private var autostartButtonDisabled: Bool {
        autostartState == .enabled || autostartState == .unavailable
    }

    private var notificationPendingText: String {
        guard let status = notificationStatus else { return "🟢Enable Notifications" }
        switch status {
        case .denied:
            return "🟢Allow notifications"
        default:
            return "🟢Enable Notifications"
        }
    }

    private var notificationButtonTitle: String {
        guard let status = notificationStatus else { return "🟢Enable Notifications" }
        switch status {
        case .denied:
            return "🟢Enable Notifications"
        case .authorized, .provisional:
            return "🟢Notifications Enabled"
        default:
            return "🟢Enable Notifications"
        }
    }

    private var notificationSkippedText: String {
        "🟢Notifications skipped (enable later in Settings)"
    }

    private var notificationButtonDisabled: Bool {
        guard let status = notificationStatus else { return false }
        switch status {
        case .authorized, .provisional:
            return true
        default:
            return false
        }
    }

    private func permissionsChecklist(accent: Color) -> some View {
        let autostartStatus: PermissionStatus = {
            if autostartState == .enabled { return .complete }
            if autostartSkipped { return .skipped }
            return .pending
        }()

        let notificationsStatusValue: PermissionStatus = {
            if let status = notificationStatus, status == .authorized || status == .provisional {
                return .complete
            }
            if notificationsSkipped { return .skipped }
            return .pending
        }()

        return VStack(alignment: .leading, spacing: 8) {
            permissionRow(
                status: accessibilityGranted ? .complete : .pending,
                pendingText: "🟢Enable Accessibility",
                completeText: "🟢Accessibility granted",
                skippedText: "",
                buttonTitle: accessibilityGranted ? "🟢Accessibility Enabled" : "🟢Enable Accessibility",
                helpText: "🟢TilesWM relies on Accessibility to arrange and manage your windows responsively.",
                accent: accent,
                action: requestAccessibilityPermission,
                buttonDisabled: accessibilityGranted
            )

            permissionRow(
                status: autostartStatus,
                pendingText: autostartPendingText,
                completeText: "🟢Autostart enabled",
                skippedText: autostartSkippedText,
                buttonTitle: autostartButtonTitle,
                helpText: "🟢Autostart relaunches TilesWM right after you log in so tiling is ready instantly.",
                accent: accent,
                action: requestAutostart,
                buttonDisabled: autostartButtonDisabled,
                onSkip: {
                    autostartSkipped = true
                },
                skipButtonDisabled: autostartState == .enabled
            )

            permissionRow(
                status: notificationsStatusValue,
                pendingText: notificationPendingText,
                completeText: "🟢Notifications enabled",
                skippedText: notificationSkippedText,
                buttonTitle: notificationButtonTitle,
                helpText: "🟢Notifications confirm profile switches so you always know which layout is active.",
                accent: accent,
                action: requestNotifications,
                buttonDisabled: notificationButtonDisabled,
                onSkip: {
                    notificationsSkipped = true
                },
                skipButtonDisabled: notificationStatus.map { $0 == .authorized || $0 == .provisional } ?? false
            )
        }
        .padding(.top, 12)
    }

    private func permissionRow(
        status: PermissionStatus,
        pendingText: String,
        completeText: String,
        skippedText: String,
        buttonTitle: String,
        helpText: String,
        accent: Color,
        action: @escaping () -> Void,
        buttonDisabled: Bool,
        onSkip: (() -> Void)? = nil,
        skipButtonDisabled: Bool = false
    ) -> some View {
        let (iconName, iconColor): (String, Color) = {
            switch status {
            case .complete:
                return ("checkmark.circle.fill", .green)
            case .pending:
                return ("xmark.circle.fill", .red)
            case .skipped:
                return ("checkmark.circle.badge.xmark", Color.gray.opacity(0.8))
            }
        }()

        let displayText: String = {
            switch status {
            case .complete:
                return completeText
            case .pending:
                return pendingText
            case .skipped:
                return skippedText.isEmpty ? pendingText : skippedText
            }
        }()

        let primaryTint: Color = {
            switch status {
            case .complete:
                return accent.opacity(0.45)
            case .skipped:
                return accent.opacity(0.35)
            case .pending:
                return accent
            }
        }()

        return HStack(alignment: .center, spacing: 0) {
            Image(systemName: iconName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(iconColor)
                .accessibilityHidden(true)

            HStack(spacing: 4) {
                Text(displayText)
                    .font(.system(size: 13, weight: .semibold))
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .help(helpText)
            }
            .padding(.leading, 8)

            Spacer(minLength: 12)

            HStack(spacing: 6) {
                Button(buttonTitle) {
                    action()
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .tint(primaryTint)
                .disabled(buttonDisabled)

                if let skipAction = onSkip, status == .pending {
                    Button("🟢Skip") {
                        skipAction()
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.mini)
                    .tint(accent.opacity(0.55))
                    .disabled(skipButtonDisabled)
                    .help("Skip this step for now")
                }
            }
        }
        .padding(.vertical, 0)
    }

    private func requestAccessibilityPermission() {
        AccessibilityHelper.shared.requestAccessibilityPermissionAndOpenSettings()
    }

    private func requestAutostart() {
        autostartSkipped = false
        switch autostartState {
        case .enabled, .unavailable:
            return
        case .requiresApproval:
            autostartService.openLoginItemsSettings()
        default:
            autostartService.enableAutostart { result in
                if case .success(let state) = result, state == .requiresApproval {
                    autostartService.openLoginItemsSettings()
                }
                if case .success(let state) = result, state == .enabled {
                    autostartSkipped = false
                }
            }
        }
    }

    private func requestNotifications() {
        notificationsSkipped = false
        switch notificationStatus {
        case .some(.authorized), .some(.provisional):
            return
        case .some(.denied):
            notificationService.openNotificationSettingsPanel()
        default:
            notificationService.requestAuthorization { granted in
                if !granted {
                    notificationService.openNotificationSettingsPanel()
                }
                if granted {
                    notificationsSkipped = false
                }
            }
        }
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

                VStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Text("🟢Need help? Visit")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)

                        Button {
                            if let url = URL(string: "https://www.tileswm.app") {
                                NSWorkspace.shared.open(url)
                            }
                        } label: {
                            Text("www.tileswm.app")
                                .font(.system(size: 13, weight: .semibold))
                                .underline()
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(accent)
                        .onHover { hovering in
                            if hovering {
                                NSCursor.pointingHand.push()
                            } else {
                                NSCursor.pop()
                            }
                        }

                        Text("🟢for tutorials, FAQs, and expert support.")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 4) {
                        Text("🟢Join our")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)

                        Button {
                            if let url = URL(string: "https://github.com/denissteinhorst/tileswm-feedback-hub") {
                                NSWorkspace.shared.open(url)
                            }
                        } label: {
                            Text("🟢Feedback Hub")
                                .font(.system(size: 13, weight: .semibold))
                                .underline()
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(accent)
                        .onHover { hovering in
                            if hovering {
                                NSCursor.pointingHand.push()
                            } else {
                                NSCursor.pop()
                            }
                        }

                        Text("🟢to share ideas, connect with the community, and hear directly from the developer.")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                }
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
                .padding(.horizontal, 40)
                .padding(.top, 18)
                .padding(.bottom, 24)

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
                .padding(.bottom, 8)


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
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .padding(.trailing, 28)
            }
        }
    .padding(.bottom, 12)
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
        let heroBackgroundColor = colorScheme == .dark ? Color(white: 0.15) : Color.white

        return HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("🟢Welcome to Tiles – Your New Window Manager")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .padding(.top, 22)
                    .padding(.leading, 28)

                Text("🟢This quick tour walks you through setting up TilesWM and mastering the essential controls.")
                    .font(.system(size: 14, weight: .light))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .padding(.leading, 28)

                languageSelector(accent: accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            appHeroIconView()
                .frame(width: 180, height: 180)
                .padding(16)
        }
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(heroBackgroundColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(accent.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: accent.opacity(0.12), radius: 18, x: 0, y: 12)
        .padding(.top, -32)
        .padding(.horizontal, 36)
        .padding(.bottom, 0)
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
    .padding(.leading, 24)
    .padding(.trailing, 22)
    .padding(.top, 22)
    }

    @ViewBuilder
    private func appHeroIconView() -> some View {
        let iconName = colorScheme == .dark ? "TilesWmAppIcon_dark" : "TilesWmAppIcon_light"
        let icon: NSImage = NSImage(named: iconName)
            ?? NSImage(named: "TilesWmAppIcon")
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
        let hasProfile = !profileStore.profiles.isEmpty
        let hasProfileWithTiles = profileStore.profiles.contains { profile in
            profile.monitors.contains { monitor in
                !monitor.tiles.isEmpty
            }
        }
        let step1Complete = coreSetupComplete
        let step2Complete = hasProfileWithTiles
        let step3Complete = step3Completed
        let isFocused = focusModel.isFocused

        let activeStep: Int
        if !step1Complete {
            activeStep = 1
        } else if !step2Complete {
            activeStep = 2
        } else {
            activeStep = 3
        }

        let heroHorizontalPadding: CGFloat = 24
    let wrapperPadding: CGFloat = 12
    let spacing: CGFloat = wrapperPadding
        let usableWidth = Theme.Window.onboarding.width - (heroHorizontalPadding * 2)
        let contentWidth = max(usableWidth - (wrapperPadding * 2), 0)
    let collapsedWidth = min(max(108, contentWidth * 0.18), contentWidth / 2.4)
        let expandedWidth = max(contentWidth - (collapsedWidth * 2) - (spacing * 2), collapsedWidth)
    let targetHeight: CGFloat = 200

        let step1Card = QuickStepItem(
            index: 1,
            title: "🟢Essential setup",
            detail: "🟢Give TilesWM the essentials so it can manage windows, start with macOS, and keep you informed.",
            accent: accent,
            isActive: isFocused && activeStep == 1,
            isComplete: step1Complete,
            isInactive: false,
            animationsDisabled: disableAnimations || !isFocused,
            disabled: false,
            accessory: AnyView(permissionsChecklist(accent: accent)),
            displayMode: activeStep == 1 ? .expanded : .collapsed,
            fixedHeight: targetHeight
        )

        let step2Card = QuickStepItem(
            index: 2,
            title: "🟢First Profile & Tile",
            detail: "🟢Tell TilesWM where windows belong. Proceed and let the on-screen guide show you how.",
            accent: accent,
            isActive: isFocused && activeStep == 2,
            isComplete: step2Complete,
            isInactive: (!step1Complete) || step2Complete,
            animationsDisabled: disableAnimations || !isFocused,
            disabled: (!step1Complete) || step2Complete,
            primaryButtonTitle: "🟢Open Profiles",
            primaryAction: {
                do {
                    try SettingsViewController.shared.showWindow(initialTab: .profiles)
                } catch {
                    SettingsViewController.shared.ensureTab(.profiles)
                }
            },
            displayMode: activeStep == 2 ? .expanded : .collapsed,
            fixedHeight: targetHeight
        )

        let step3Card = QuickStepItem(
            index: 3,
            title: "🟢Try it out",
            detail: "🟢Hold the utility key while dragging this onboarding window — release over a highlighted tile to snap it into place instantly.",
            accent: accent,
            isActive: isFocused && activeStep == 3,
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
            displayMode: activeStep == 3 ? .expanded : .collapsed,
            fixedHeight: targetHeight
        )

        let widthForStep: (Int) -> CGFloat = { index in
            index == activeStep ? expandedWidth : collapsedWidth
        }

        return HStack(alignment: .top, spacing: spacing) {
            Group {
                step1Card
                    .frame(width: widthForStep(1), alignment: .topLeading)
            }

            Group {
                step2Card
                    .frame(width: widthForStep(2), alignment: .topLeading)
            }

            Group {
                step3Card
                    .frame(width: widthForStep(3), alignment: .topLeading)
            }
        }
        .frame(width: usableWidth, alignment: .topLeading)
        .padding(.horizontal, ( heroHorizontalPadding + wrapperPadding))
        .padding(.top, 16)
        .animation(disableAnimations ? .none : .spring(response: 0.62, dampingFraction: 0.82, blendDuration: 0.18), value: activeStep)
        .animation(disableAnimations ? .none : .spring(response: 0.62, dampingFraction: 0.82, blendDuration: 0.18), value: step1Complete)
        .animation(disableAnimations ? .none : .spring(response: 0.62, dampingFraction: 0.82, blendDuration: 0.18), value: step2Complete)
        .animation(disableAnimations ? .none : .spring(response: 0.62, dampingFraction: 0.82, blendDuration: 0.18), value: step3Complete)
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

    // restoreWindowToDesignedSize removed per request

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
    enum DisplayMode {
        case expanded
        case collapsed
    }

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
    var displayMode: DisplayMode = .expanded
    var fixedHeight: CGFloat? = nil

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
        .animation(animationsDisabled ? .none : .spring(response: 0.6, dampingFraction: 0.82, blendDuration: 0.2), value: displayMode)
        .animation(animationsDisabled ? .none : .spring(response: 0.6, dampingFraction: 0.82, blendDuration: 0.2), value: isActive)
        .animation(animationsDisabled ? .none : .spring(response: 0.6, dampingFraction: 0.82, blendDuration: 0.2), value: isComplete)

        return card
            .frame(height: fixedHeight, alignment: .top)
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

                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)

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
    private var hasExpandedBottomContent: Bool { displayMode == .expanded && (hasAccessory || hasPrimaryAction) }

    @ViewBuilder
    private var bottomContent: some View {
        VStack(alignment: .leading, spacing: 12) {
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
        .padding(.vertical, 2)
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
