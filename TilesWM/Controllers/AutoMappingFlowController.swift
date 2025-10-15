import SwiftUI
import AppKit

final class AutoMappingFlowController {
    static let shared = AutoMappingFlowController()

    private init() {}

    func begin() {
        // Ensure Settings is visible and on Profiles tab; then ask SettingsView to show overlay
        try? SettingsViewController.shared.showWindow(initialTab: .profiles)
        NotificationCenter.default.post(name: .showAutoMappingModal, object: nil)
    }

    func cancel() {
        NotificationCenter.default.post(name: .showAutoMappingModal, object: nil, userInfo: ["hide": true])
    }

    func generateTiles() {
        ProfileListViewController.shared.createAutoMappedProfile()
        NotificationCenter.default.post(name: .showAutoMappingModal, object: nil, userInfo: ["hide": true])
        SettingsViewController.shared.ensureTab(.profiles)
    }
}
