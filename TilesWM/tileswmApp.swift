// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

//
//  tileswmApp.swift
//  tileswm
//
//  Created by Denis Steinhorst on 20.02.25.
//

import SwiftUI
import CoreFoundation
import AppKit

@main
struct tileswmApp: App {
    // Disable AppKit state restoration via delegate
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var globalStore = GlobalStore.shared
    @StateObject private var profileListController = ProfileListViewController.shared
    @State private var showSettings = false

    // Create a helper class to handle settings window operations
    private let windowManager = AppWindowManager()

    init() {
        // Initialize localization service with user's preferred language
        let savedLanguage = GlobalStore.shared.settings.displayLanguage
        LocalizationService.shared.setLanguage(savedLanguage)

        // Now that both services are initialized, enable cross-communication
        LocalizationService.enableDebugLogging()
        DebugStore.shared.initializeMessageSources()

        // Initialize helper to keep permission state in sync (no auto-prompt)
        _ = AccessibilityHelper.shared
        DispatchQueue.global(qos: .userInitiated).async {
            _ = WindowObserver.shared // Initialize window observer
            _ = WindowManager.shared // Initialize window manager
        }
        // Start monitoring cursor position
        GlobalStore.shared.startMonitoringCursorPosition()
    }

    var body: some Scene {
        // Provide an empty settings scene to satisfy App protocol requirements.
        Settings { EmptyView() }
    }
}

// Window manager class to handle window operations
class AppWindowManager {
    // Make the method static so it can be called without an instance
    static func openSettingsWindow() {
        // Use the SettingsViewController to show the window
        do {
            try SettingsViewController.shared.showWindow()
        } catch {
            print(LocalizationService.shared.string("errors.opening_settings", error.localizedDescription))

            // Fallback approach - find and activate settings window directly
            for window in NSApplication.shared.windows {
                if window.identifier == Theme.Window.settings.identifier {
                    window.makeKeyAndOrderFront(nil)
                    NSApp.activate(ignoringOtherApps: true)
                    DispatchQueue.main.async {
                        if NSApp.activationPolicy() != .regular {
                            NSApp.setActivationPolicy(.regular)
                        }
                    }
                    return
                }
            }
        }
    }
}
