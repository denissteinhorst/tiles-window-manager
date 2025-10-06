import SwiftUI

struct TrayMenuView: View {
    @StateObject private var profileController = ProfileListViewController.shared
    @EnvironmentObject private var globalStore: GlobalStore

    var body: some View {
        VStack(spacing: 0) {
            if globalStore.global.hasAccessibilityPerm {
                TitleBar()
                ProfilesHeader()
                AddProfileRow()
                ProfileListView()
                MenuSection()
            } else {
                // Limited menu when Accessibility permission is missing
                VStack(spacing: -2) {
                    MenuItem(title: "🟢No Authorization to move Windows", color: .secondary, action: nil, isDisabled: true)
                    MenuItem(
                        title: "🟢Authorize",
                        action: { AccessibilityHelper.shared.requestAccessibilityPermissionAndOpenSettings() }
                    )
                    MenuItem(
                        title: "🟢Quit",
                        action: { closeApplication() }
                    )
                }
                .padding(.bottom, -3)
            }
        }
        .fixedSize(horizontal: false, vertical: false)
        .padding(.horizontal, Theme.Padding.horizontal)
        .padding(.vertical, Theme.Padding.vertical)
        .onAppear {
            profileController.updateMonitorStatus()
        }
        .onDisappear {
            profileController.finalizeEdits()
        }
    }
}

struct ProfilesHeader: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // System-style section label (like Control Center / menu extra category headers)
        Text("🟢PROFILES")
            .font(.system(size: 10, weight: .semibold, design: .default))
            .foregroundColor(.secondary)
            .tracking(0.8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6) // align with menu item horizontal padding
            .padding(.top, 4)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

struct TitleBar: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var globalStore: GlobalStore

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Tiles Window Manager")
                .font(.system(size: Theme.Sizes.titleFontSize, weight: .bold))
                .padding(.leading, 4)
                .padding(.top, Theme.Padding.vertical)
                .padding(.bottom, 2) // leave a little space before section header
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundColor(Theme.textColor(for: colorScheme))
        }
    }
}

struct MenuSection: View {
    @StateObject private var profileStore = ProfileStore.shared

    var body: some View {
        VStack(spacing: -2) {
            // Top divider to match style of internal menu dividers; replaces the removed one in parent
            Divider()
                .padding(.bottom, 3)
            MenuItem(title: "🟢About", icon: "info.circle", action: showAboutWindow)
            MenuItem(title: "🟢Settings", icon: "gearshape", action: showSettingsWindow)
            MenuItem(title: "🟢Restart TilesWM", icon: "arrow.clockwise", action: restartApplication).padding(.bottom, 3)
            Divider()
            MenuItem(title: "🟢Test Alert", icon: "exclamationmark.triangle", action: showTestAlert).padding(.vertical, 3)
            Divider()
            MenuItem(title: "🟢Quit TilesWM", icon: "xmark", action: closeApplication).padding(.top, 3)
        }
        .padding(.bottom, -3)
    }

    private func showAboutWindow() {
        do {
            try AboutWindowController.shared.showWindow()
        } catch {
            print("Error: \(error)")
        }
    }

    private func showSettingsWindow() {
        do {
            try SettingsViewController.shared.showWindow(initialTab: .general)
            SettingsViewController.shared.ensureTab(.general)
        } catch {
            print("Error: \(error)")
        }
    }

    private func showTestAlert() {
        ErrorAlertViewController.shared.showError(
            error: NSError(
                domain: "TestError",
                code: 42,
                userInfo: [NSLocalizedDescriptionKey: "This is a test error"]
            ),
            title: "Test Error Alert",
            additionalInfo: "This is additional information about the test error"
        )
    }
}

struct ProfileRow: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let textColor = colorScheme == .dark ? Color.white : Color.black
        HStack {
            Text("🟢Profile Name")
                .frame(maxWidth: .infinity, alignment: .leading)
            HoverableIcon(
                systemName: "slider.horizontal.3",
                tooltip: "Click to edit this Profile",
                color: textColor
            )
            .padding(.trailing, 0) // Reduced from 4 to 2
            HoverableIcon(
                systemName: "trash",
                tooltip: "Click to delete Profile",
                color: textColor
            )
        }
        .frame(height: 18)  // Match MenuItem height
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .foregroundColor(textColor)
    }
}

struct MenuItem: View {
    let title: String
    var icon: String = ""
    var color: Color = .primary
    var action: (() -> Void)? = nil
    var isDisabled: Bool = false
    @State private var isHovered: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let textColor = colorScheme == .dark ? Color.white : Color.black
        Group {
            if icon.isEmpty {
                Text(title)
                    .frame(height: 18)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 0) {
                    Image(systemName: icon)
                    Text(title)
                        .padding(.leading, 8)
                }
                .frame(height: 18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(ColorStore.shared.accentColor)
                .opacity((isHovered && !isDisabled) ? 1 : 0)
                .padding(.vertical, 3)
        )
        .foregroundColor(isDisabled ? .secondary : (isHovered ? .white : textColor))
        .opacity(isDisabled ? 0.6 : 1.0)
        .onHover { hovering in isHovered = hovering && !isDisabled }
        .onTapGesture {
            guard !isDisabled else { return }
            action?()
        }
    }
}

struct HoverableIcon: View {
    let systemName: String
    let tooltip: String
    let color: Color
    @State private var isHovered = false

    var body: some View {
        Image(systemName: systemName)
            .foregroundColor(isHovered ? .white : color)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(isHovered ? ColorStore.shared.accentColor : Color.clear)
                    .padding(-4)
            )
            .padding(4)
            .onHover { hovering in
                isHovered = hovering
            }
            .help(tooltip)
            .contentShape(Rectangle())
    }
}

struct AddProfileRow: View {
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var profileController = ProfileListViewController.shared
    @StateObject private var profileStore = ProfileStore.shared  // Add this line
    @State private var isLoading = false
    @State private var fillProgress: CGFloat = 0
    @State private var loadTimer: Timer?

    var body: some View {
        let textColor = colorScheme == .dark ? Color.white : Color.black
        let isLimitReached = profileStore.profiles.count >= 8

        HStack {
            Spacer()
            ZStack {
                if isLoading {
                    Circle()
                        .stroke(Theme.textColor(for: colorScheme), lineWidth: 1.5)
                        .frame(width: 12, height: 12)
                        .padding(.trailing, 6)
                        .padding(.leading, 5)

                    Circle()
                        .trim(from: 0, to: fillProgress)
                        .stroke(ColorStore.shared.accentColor, lineWidth: 1.5)
                        .frame(width: 12, height: 12)
                        .rotationEffect(.degrees(-90))
                        .padding(.trailing, 6)
                        .padding(.leading, 5)
                } else {
                    HoverableIcon(
                        systemName: "plus",
                        tooltip: isLimitReached ? "🟢Maximum of 8 profiles reached" : "🟢Click to add a New Profile",
                        color: isLimitReached ? .gray : textColor
                    )
                    .onTapGesture {
                        guard !isLoading && !isLimitReached else { return }
                        profileController.createProfile()
                        startLoadingAnimation()
                    }
                }
            }
        }
        .opacity(isLimitReached ? 0.5 : 1.0)
        .frame(height: 18)
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .padding(.bottom, 6)
    }

    private func startLoadingAnimation() {
        isLoading = true
        fillProgress = 0

        loadTimer?.invalidate()
        loadTimer = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { timer in
            fillProgress += 0.03
            if fillProgress >= 1.0 {
                timer.invalidate()
                isLoading = false
                fillProgress = 0
            }
        }
    }
}
