// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import Combine
import AppKit
import UserNotifications
import UniformTypeIdentifiers

/// Centralised helper for delivering user notifications while accommodating the
/// LSUIElement (menu bar) lifecycle.
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()

    private let center = UNUserNotificationCenter.current()
    private let debugStore = DebugStore.shared
    private var statusPollingCancellable: AnyCancellable?
    private let authorizationStatusSubject = CurrentValueSubject<UNAuthorizationStatus?, Never>(nil)

    var authorizationStatusPublisher: AnyPublisher<UNAuthorizationStatus?, Never> {
        authorizationStatusSubject.eraseToAnyPublisher()
    }

    var authorizationStatus: UNAuthorizationStatus? { authorizationStatusSubject.value }

    private override init() {
        super.init()
        center.delegate = self
        NotificationAccentIconCache.shared.prewarmCache()
        refreshAuthorizationStatus()
    }

    func refreshAuthorizationStatus(completion: ((UNAuthorizationStatus) -> Void)? = nil) {
        center.getNotificationSettings { [weak self] settings in
            guard let self else { return }
            DispatchQueue.main.async {
                let newStatus = settings.authorizationStatus
                let oldStatus = self.authorizationStatusSubject.value

                // Always send the status to ensure subscribers are notified
                self.authorizationStatusSubject.send(newStatus)

                // Log status changes for debugging
                if newStatus != oldStatus {
                    self.debugStore.addMessage(
                        source: "NotificationService",
                        message: "Notification status changed: \(String(describing: oldStatus)) → \(String(describing: newStatus))",
                        group: "Informal"
                    )
                }

                self.evaluatePollingTermination(for: newStatus)
                completion?(newStatus)
            }
        }
    }

    func requestAuthorization(completion: ((Bool) -> Void)?) {
        // Start polling to catch permission changes, even if the native prompt is shown
        beginAuthorizationStatusPolling()

        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error {
                self.debugStore.addMessage(
                    source: "NotificationService",
                    message: "Failed to request notification authorisation: \(error.localizedDescription)",
                    group: "Error"
                )
            }
            DispatchQueue.main.async {
                // Refresh status immediately
                self.refreshAuthorizationStatus()

                // If granted, do a second refresh after a short delay to ensure OS has updated
                if granted {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        self.refreshAuthorizationStatus()
                    }
                }

                completion?(granted)
            }
        }
    }

    func openNotificationSettingsPanel() {
        let urls = [
            URL(string: "x-apple.systempreferences:com.apple.preference.notifications"),
            URL(fileURLWithPath: "/System/Library/PreferencePanes/Notifications.prefPane")
        ].compactMap { $0 }

        guard let url = urls.first(where: { NSWorkspace.shared.open($0) }) else {
            debugStore.addMessage(
                source: "NotificationService",
                message: "Unable to open notifications settings pane",
                group: "Error"
            )
            return
        }

        debugStore.addMessage(
            source: "NotificationService",
            message: "Opened notification settings pane via \(url.absoluteString)",
            group: "Informal"
        )

        beginAuthorizationStatusPolling()
    }

    func notifyProfileActivated(profile: Profile) {
        center.getNotificationSettings { [weak self] settings in
            guard let self else { return }
            switch settings.authorizationStatus {
            case .notDetermined:
                self.requestAuthorization { granted in
                    if granted { self.deliverProfileActivationNotification(for: profile) }
                }
            case .authorized, .provisional:
                self.deliverProfileActivationNotification(for: profile)
            default:
                break
            }
            self.refreshAuthorizationStatus()
        }
    }

    private func beginAuthorizationStatusPolling(interval: TimeInterval = 1.0, timeout: TimeInterval = 15.0) {
        statusPollingCancellable?.cancel()
        let deadline = Date().addingTimeInterval(timeout)
        refreshAuthorizationStatus()
        statusPollingCancellable = Timer.publish(every: interval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self else { return }
                self.refreshAuthorizationStatus()
                if Date() >= deadline {
                    self.stopAuthorizationStatusPolling()
                }
            }
    }

    private func stopAuthorizationStatusPolling() {
        statusPollingCancellable?.cancel()
        statusPollingCancellable = nil
    }

    private func evaluatePollingTermination(for status: UNAuthorizationStatus) {
        switch status {
        case .authorized, .provisional:
            stopAuthorizationStatusPolling()
        default:
            break
        }
    }

    private func deliverProfileActivationNotification(for profile: Profile) {
        let performDelivery = { [weak self] in
            guard let self else { return }

            let content = UNMutableNotificationContent()
            content.title = "TilesWM"
            let baseMessage = LocalizationService.shared.string("notifications.profile_active_message", profile.name)
            let quotedProfile = "\"\(profile.name)\""
            if let range = baseMessage.range(of: profile.name) {
                var remainder = baseMessage
                remainder.replaceSubrange(range, with: "")
                while remainder.contains("  ") {
                    remainder = remainder.replacingOccurrences(of: "  ", with: " ")
                }
                remainder = remainder.trimmingCharacters(in: .whitespacesAndNewlines)
                content.body = remainder.isEmpty ? quotedProfile : "\(quotedProfile) - \(remainder)"
            } else {
                content.body = "\(quotedProfile) - \(baseMessage)"
            }
            content.sound = nil

            self.debugStore.addMessage(
                source: "NotificationService",
                message: "Profile '\(profile.name)' accentColorOverride: \(profile.accentColorOverride?.rawValue ?? "nil (using global)")",
                group: "Informal"
            )

            var cleanupURL: URL?

            if let override = profile.accentColorOverride, override != .system {
                if let iconURL = NotificationAccentIconCache.shared.attachmentURL(for: override) {
                    do {
                        let attachment = try UNNotificationAttachment(
                            identifier: "accent-color-\(override.rawValue)",
                            url: iconURL,
                            options: [UNNotificationAttachmentOptionsTypeHintKey: UTType.png.identifier]
                        )
                        content.attachments = [attachment]
                        cleanupURL = iconURL
                    } catch {
                        self.debugStore.addMessage(
                            source: "NotificationService",
                            message: "Failed to load cached notification icon: \(error.localizedDescription)",
                            group: "Error"
                        )
                    }
                } else {
                    self.debugStore.addMessage(
                        source: "NotificationService",
                        message: "No cached notification icon available for preference \(override.rawValue)",
                        group: "Warning"
                    )
                }
            }

            let request = UNNotificationRequest(
                identifier: "profile-activated-\(UUID().uuidString)",
                content: content,
                trigger: nil
            )

            self.center.add(request) { [weak self] error in
                guard let self else { return }
                if let error = error {
                    self.debugStore.addMessage(
                        source: "NotificationService",
                        message: "Failed to deliver profile notification: \(error.localizedDescription)",
                        group: "Error"
                    )
                }

                if let fileURL = cleanupURL {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
                        try? FileManager.default.removeItem(at: fileURL)
                    }
                }
            }
        }

        if Thread.isMainThread {
            performDelivery()
        } else {
            DispatchQueue.main.async(execute: performDelivery)
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
    completionHandler([.banner])
    }
}
