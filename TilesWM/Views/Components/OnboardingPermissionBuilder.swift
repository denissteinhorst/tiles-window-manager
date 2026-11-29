// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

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
            pendingText: LocalizationService.shared.string("onboarding.permissions.accessibility.pending"),
            completeText: LocalizationService.shared.string("onboarding.permissions.accessibility.complete"),
            buttonTitle: input.accessibilityGranted ? LocalizationService.shared.string("onboarding.permissions.accessibility.button_enabled") : LocalizationService.shared.string("onboarding.permissions.accessibility.button_enable"),
            helpText: LocalizationService.shared.string("onboarding.permissions.accessibility.help"),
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
                return LocalizationService.shared.string("onboarding.permissions.autostart.pending_approval")
            case .unavailable:
                return LocalizationService.shared.string("onboarding.permissions.autostart.unavailable")
            default:
                return LocalizationService.shared.string("onboarding.permissions.autostart.pending")
            }
        }()

        let buttonTitle: String = {
            switch input.autostartState {
            case .requiresApproval:
                return LocalizationService.shared.string("onboarding.permissions.autostart.button_open_login")
            case .enabled:
                return LocalizationService.shared.string("onboarding.permissions.autostart.button_enabled")
            case .unavailable:
                return LocalizationService.shared.string("onboarding.permissions.autostart.button_unavailable")
            default:
                return LocalizationService.shared.string("onboarding.permissions.autostart.button_enable")
            }
        }()

        let buttonDisabled = input.autostartState == .enabled || input.autostartState == .unavailable

        return OnboardingPermissionRow.Model(
            id: "autostart",
            status: status,
            pendingText: pendingText,
            completeText: LocalizationService.shared.string("onboarding.permissions.autostart.complete"),
            skippedText: LocalizationService.shared.string("onboarding.permissions.autostart.skipped"),
            buttonTitle: buttonTitle,
            helpText: LocalizationService.shared.string("onboarding.permissions.autostart.help"),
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
            guard let value = input.notificationStatus else { return LocalizationService.shared.string("onboarding.permissions.notifications.pending") }
            switch value {
            case .denied:
                return LocalizationService.shared.string("onboarding.permissions.notifications.allow")
            default:
                return LocalizationService.shared.string("onboarding.permissions.notifications.pending")
            }
        }()

        let buttonTitle: String = {
            guard let value = input.notificationStatus else { return LocalizationService.shared.string("onboarding.permissions.notifications.button_enable") }
            switch value {
            case .denied:
                return LocalizationService.shared.string("onboarding.permissions.notifications.button_enable")
            case .authorized, .provisional:
                return LocalizationService.shared.string("onboarding.permissions.notifications.button_enabled")
            default:
                return LocalizationService.shared.string("onboarding.permissions.notifications.button_enable")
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
            completeText: LocalizationService.shared.string("onboarding.permissions.notifications.complete"),
            skippedText: LocalizationService.shared.string("onboarding.permissions.notifications.skipped"),
            buttonTitle: buttonTitle,
            helpText: LocalizationService.shared.string("onboarding.permissions.notifications.help"),
            buttonDisabled: buttonDisabled,
            onAction: input.requestNotifications,
            onSkip: {
                input.skipNotifications()
            },
            skipButtonDisabled: skipDisabled
        )
    }
}
