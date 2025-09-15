import SwiftUI
import AppKit
import UniformTypeIdentifiers

final class SettingsViewController: BaseWindowController {
    static let shared = SettingsViewController()

    private init() {
        super.init(windowType: .settings)
    }

    func showWindow() throws {
        let settingsView = SettingsView(profileController: ProfileListViewController.shared)
        let hostingView = NSHostingView(rootView: settingsView)

        try super.showWindow(
            width: Theme.Window.settings.width,
            height: Theme.Window.settings.height,
            title: Theme.Window.settings.title,
            view: hostingView
        )
    }
}
