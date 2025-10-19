import SwiftUI
import UserNotifications

/// OnboardingPermissionBuilder produces the permission rows for onboarding based on current app state.
struct OnboardingPermissionBuilder {
    struct Input {
        let accessibilityGranted: Bool
        let autostartState: AutostartService.State
        let autostartSkipped: Bool
        let notificationStatus: UNAuthorizationStatus?
        let notificationsSkipped: Bool
        let requestAccessibility: () -> Void
        let requestAutostart: () -> Void
        let requestNotifications: () -> Void
        let skipAutostart: () -> Void
        let skipNotifications: () -> Void
    }

    static func makeRows(from input: Input) -> [OnboardingPermissionRow.Model] {
        let accessibilityRow = makeAccessibilityRow(input: input)
        let autostartRow = makeAutostartRow(input: input)
        let notificationsRow = makeNotificationsRow(input: input)
        return [accessibilityRow, autostartRow, notificationsRow]
    }

    private static func makeAccessibilityRow(input: Input) -> OnboardingPermissionRow.Model {
        OnboardingPermissionRow.Model(
            id: "accessibility",
            status: input.accessibilityGranted ? .complete : .pending,
            pendingText: "🟢Enable Accessibility",
            completeText: "🟢Accessibility granted",
            buttonTitle: input.accessibilityGranted ? "🟢Accessibility Enabled" : "🟢Enable Accessibility",
            helpText: "🟢TilesWM relies on Accessibility to arrange and manage your windows responsively.",
            buttonDisabled: input.accessibilityGranted,
            onAction: input.requestAccessibility
        )
    }

    private static func makeAutostartRow(input: Input) -> OnboardingPermissionRow.Model {
        let status: OnboardingPermissionRow.Status = {
            if input.autostartState == .enabled { return .complete }
            if input.autostartSkipped { return .skipped }
            return .pending
        }()

        let pendingText: String = {
            switch input.autostartState {
            case .requiresApproval:
                return "🟢Approve Autostart in Login Items"
            case .unavailable:
                return "🟢Autostart unavailable on this macOS version"
            default:
                return "🟢Enable Autostart"
            }
        }()

        let buttonTitle: String = {
            switch input.autostartState {
            case .requiresApproval:
                return "🟢Open Login Items"
            case .enabled:
                return "🟢Autostart Enabled"
            case .unavailable:
                return "🟢Autostart Unavailable"
            default:
                return "🟢Enable Autostart"
            }
        }()

        let buttonDisabled = input.autostartState == .enabled || input.autostartState == .unavailable

        return OnboardingPermissionRow.Model(
            id: "autostart",
            status: status,
            pendingText: pendingText,
            completeText: "🟢Autostart enabled",
            skippedText: "🟢Autostart skipped (enable later in Settings)",
            buttonTitle: buttonTitle,
            helpText: "🟢Autostart relaunches TilesWM right after you log in so tiling is ready instantly.",
            buttonDisabled: buttonDisabled,
            onAction: input.requestAutostart,
            onSkip: {
                input.skipAutostart()
            },
            skipButtonDisabled: input.autostartState == .enabled
        )
    }

    private static func makeNotificationsRow(input: Input) -> OnboardingPermissionRow.Model {
        let status: OnboardingPermissionRow.Status = {
            if let value = input.notificationStatus, value == .authorized || value == .provisional {
                return .complete
            }
            if input.notificationsSkipped { return .skipped }
            return .pending
        }()

        let pendingText: String = {
            guard let value = input.notificationStatus else { return "🟢Enable Notifications" }
            switch value {
            case .denied:
                return "🟢Allow notifications"
            default:
                return "🟢Enable Notifications"
            }
        }()

        let buttonTitle: String = {
            guard let value = input.notificationStatus else { return "🟢Enable Notifications" }
            switch value {
            case .denied:
                return "🟢Enable Notifications"
            case .authorized, .provisional:
                return "🟢Notifications Enabled"
            default:
                return "🟢Enable Notifications"
            }
        }()

        let buttonDisabled: Bool = {
            guard let value = input.notificationStatus else { return false }
            switch value {
            case .authorized, .provisional:
                return true
            default:
                return false
            }
        }()

        let skipDisabled = input.notificationStatus.map { $0 == .authorized || $0 == .provisional } ?? false

        return OnboardingPermissionRow.Model(
            id: "notifications",
            status: status,
            pendingText: pendingText,
            completeText: "🟢Notifications enabled",
            skippedText: "🟢Notifications skipped (enable later in Settings)",
            buttonTitle: buttonTitle,
            helpText: "🟢Notifications confirm profile switches so you always know which layout is active.",
            buttonDisabled: buttonDisabled,
            onAction: input.requestNotifications,
            onSkip: {
                input.skipNotifications()
            },
            skipButtonDisabled: skipDisabled
        )
    }
}
