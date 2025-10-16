import Foundation
import UserNotifications

/// Centralised helper for delivering user notifications while accommodating the
/// LSUIElement (menu bar) lifecycle.
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()

    private let center = UNUserNotificationCenter.current()
    private let debugStore = DebugStore.shared

    private override init() {
        super.init()
        center.delegate = self
        primeAuthorizationState()
    }

    private func primeAuthorizationState() {
        center.getNotificationSettings { [weak self] settings in
            guard let self else { return }
            if settings.authorizationStatus == .notDetermined {
                self.requestAuthorization(completion: nil)
            }
        }
    }

    func requestAuthorization(completion: ((Bool) -> Void)?) {
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error {
                self.debugStore.addMessage(
                    source: "NotificationService",
                    message: "Failed to request notification authorisation: \(error.localizedDescription)",
                    group: "Error"
                )
            }
            completion?(granted)
        }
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
        }
    }

    private func deliverProfileActivationNotification(profileName: String) {
        let content = UNMutableNotificationContent()
        content.title = "TilesWM"
    content.body = "\(profileName) - 🟢is now active."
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
