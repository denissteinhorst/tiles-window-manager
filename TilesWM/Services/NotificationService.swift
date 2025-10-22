import Foundation
import Combine
import AppKit
import UserNotifications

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

    func notifyProfileActivated(named profileName: String) {
        center.getNotificationSettings { [weak self] settings in
            guard let self else { return }
            switch settings.authorizationStatus {
            case .notDetermined:
                self.requestAuthorization { granted in
                    if granted { self.deliverProfileActivationNotification(profileName: profileName) }
                }
            case .authorized, .provisional:
                self.deliverProfileActivationNotification(profileName: profileName)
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

    private func deliverProfileActivationNotification(profileName: String) {
        let content = UNMutableNotificationContent()
        content.title = "TilesWM"
        content.body = LocalizationService.shared.string("notifications.profile_active_message", profileName)
        content.sound = nil

        let request = UNNotificationRequest(
            identifier: "profile-activated-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )

        center.add(request) { [weak self] error in
            guard let self, let error else { return }
            self.debugStore.addMessage(
                source: "NotificationService",
                message: "Failed to deliver profile notification: \(error.localizedDescription)",
                group: "Error"
            )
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
