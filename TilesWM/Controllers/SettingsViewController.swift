// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit
import UniformTypeIdentifiers

final class SettingsViewController: BaseWindowController {
    static let shared = SettingsViewController()
    // Tracks the live selected tab inside SettingsView (updated via state changes)
    static var currentSelectedTab: SettingsTab? = nil

    private struct HeightConstraints {
        let resolvedHeight: CGFloat
        let permittedMaxHeight: CGFloat
        let clampedToAvailableHeight: Bool
    }

    private init() {
        super.init(windowType: .settings)
    }

    func showWindow(initialTab: SettingsTab? = nil) throws {
        let settingsView = SettingsView(profileController: ProfileListViewController.shared, preferredTab: initialTab)
        let hostingView = NSHostingView(rootView: settingsView)
        let settings = GlobalStore.shared.settings
        let storedHeight = settings.settingsViewHeight.map { CGFloat($0) }
        let heightConstraints = resolveHeightConstraints(storedHeight: storedHeight, settings: settings)

        if heightConstraints.clampedToAvailableHeight {
            suppressSettingsHeightPersistence()
        }

        try super.showWindow(
            width: Theme.Window.settings.width,
            height: heightConstraints.resolvedHeight,
            title: Theme.Window.settings.title,
            view: hostingView
        )

        if let window = currentWindow {
            window.maxSize = NSSize(width: Theme.Window.settings.width, height: heightConstraints.permittedMaxHeight)
        }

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

    private func resolveHeightConstraints(storedHeight: CGFloat?, settings: AppSettings) -> HeightConstraints {
        let baseHeight = storedHeight ?? Theme.Window.settings.height
        let minHeight = SettingsWindowMetrics.minHeight
        let targetScreen = SettingsViewController.determineTargetScreen(
            storedPosition: settings.settingsViewPosition,
            estimatedHeight: baseHeight
        )
        let availableHeight: CGFloat = {
            if let screen = targetScreen ?? NSScreen.main {
                let menuBar = getMacOsTaskbarHeight(forMonitor: screen.localizedName)
                return max(0, screen.frame.height - menuBar)
            }
            return SettingsWindowMetrics.maxHeight
        }()
        let permittedMax = max(min(availableHeight, SettingsWindowMetrics.maxHeight), minHeight)
        let resolvedHeight = min(max(baseHeight, minHeight), permittedMax)
        let clamped = abs(resolvedHeight - baseHeight) > 0.5
        return HeightConstraints(
            resolvedHeight: resolvedHeight,
            permittedMaxHeight: permittedMax,
            clampedToAvailableHeight: clamped
        )
    }

    private static func determineTargetScreen(storedPosition: SettingsWindowPosition?, estimatedHeight: CGFloat) -> NSScreen? {
        if let storedPosition {
            let rect = NSRect(
                x: storedPosition.x,
                y: storedPosition.y,
                width: Theme.Window.settings.width,
                height: estimatedHeight
            )
            if let screen = NSScreen.screens.first(where: { screen in
                screen.visibleFrame.intersects(rect) || screen.frame.intersects(rect)
            }) {
                return screen
            }
        }
        return NSScreen.main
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
        if let settingsWindow = NSApp.windows.first(where: { $0.identifier == Theme.Window.settings.identifier }) {
            settingsWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    deinit {
        // No observers to remove now
    }
}
