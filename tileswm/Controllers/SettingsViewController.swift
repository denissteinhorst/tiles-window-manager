import SwiftUI
import AppKit
import UniformTypeIdentifiers

final class SettingsViewController: BaseWindowController {
    static let shared = SettingsViewController()
    // Tracks the live selected tab inside SettingsView (updated via state changes)
    static var currentSelectedTab: SettingsTab? = nil

    private init() {
        super.init(windowType: .settings)
    }

    func showWindow(initialTab: SettingsTab? = nil) throws {
        let settingsView = SettingsView(profileController: ProfileListViewController.shared, preferredTab: initialTab)
        let hostingView = NSHostingView(rootView: settingsView)
        let storedHeight = GlobalStore.shared.settings.settingsViewHeight.map { CGFloat($0) }
        let targetHeight = storedHeight ?? Theme.Window.settings.height
        let clampedHeight = min(max(targetHeight, SettingsWindowMetrics.minHeight), SettingsWindowMetrics.maxHeight)

        try super.showWindow(
            width: Theme.Window.settings.width,
            height: clampedHeight,
            title: Theme.Window.settings.title,
            view: hostingView
        )

        // If we reused an existing window (i.e., Settings already open) the new SettingsView
        // isn't applied; force tab switch if an initialTab was requested and differs.
        if let initialTab, SettingsViewController.currentSelectedTab != initialTab {
            // Post twice to overcome race with SwiftUI view state updates.
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .switchSettingsTab, object: nil, userInfo: ["tab": initialTab.rawValue])
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                NotificationCenter.default.post(name: .switchSettingsTab, object: nil, userInfo: ["tab": initialTab.rawValue])
            }
        }
    }

    func ensureTab(_ tab: SettingsTab) {
        if SettingsViewController.currentSelectedTab != tab {
            NotificationCenter.default.post(name: .switchSettingsTab, object: nil, userInfo: ["tab": tab.rawValue])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                if SettingsViewController.currentSelectedTab != tab {
                    NotificationCenter.default.post(name: .switchSettingsTab, object: nil, userInfo: ["tab": tab.rawValue])
                }
            }
        }
        // Always refocus settings window when ensureTab is invoked
        if let settingsWindow = NSApp.windows.first(where: { $0.title == Theme.Window.settings.title }) {
            settingsWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    deinit {
        // No observers to remove now
    }
}
