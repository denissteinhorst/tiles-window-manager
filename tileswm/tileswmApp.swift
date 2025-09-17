//
//  tileswmApp.swift
//  tileswm
//
//  Created by Denis Steinhorst on 20.02.25.
//

import SwiftUI
import CoreFoundation

@main
struct tileswmApp: App {
    @StateObject private var menuState = MenuBarState()
    @StateObject private var globalStore = GlobalStore.shared
    @StateObject private var profileListController = ProfileListViewController.shared
    @State private var showSettings = false

    // Create a helper class to handle settings window operations
    private let windowManager = AppWindowManager()

    init() {
        // Initialize on main to avoid delaying permission prompt
        _ = AccessibilityHelper.shared
        DispatchQueue.global(qos: .userInitiated).async {
            _ = WindowObserver.shared // Initialize window observer
            _ = WindowManager.shared // Initialize window manager
        }
        // Start monitoring cursor position
        GlobalStore.shared.startMonitoringCursorPosition()

        // Eagerly initialize the XPC service so it's ready when the app starts
        XPCServiceClient.shared.warmUp()
    }

    var body: some Scene {
        // Menu Bar Scene
        MenuBarExtra {
            TrayMenuView()
                .environmentObject(globalStore) // Pass the initialized store
                .onAppear { [menuState] in
                    menuState.isMenuVisible = true
                }
                .onDisappear { [menuState] in
                    menuState.isMenuVisible = false
                }
        } label: {
            Image(systemName: menuState.isMenuVisible ? "rectangle.grid.2x2.fill" : "rectangle.grid.2x2")
        }
        .menuBarExtraStyle(.window)

        // Settings Window Scene
        WindowGroup("Settings") {
            SettingsView(profileController: profileListController)
                // Do not auto-activate; explicit opening will handle focus
        }
        .defaultPosition(.center)
        .defaultSize(width: 800, height: 600)
        .windowResizability(.contentSize)
        .windowStyle(.titleBar)
        .handlesExternalEvents(matching: Set(arrayLiteral: "*"))
    }
}

// Add this class to manage menu state
class MenuBarState: ObservableObject {
    @Published var isMenuVisible: Bool = false
}

// Window manager class to handle window operations
class AppWindowManager {
    // Make the method static so it can be called without an instance
    static func openSettingsWindow() {
        // Use the SettingsViewController to show the window
        do {
            try SettingsViewController.shared.showWindow()
        } catch {
            print("Error opening settings window: \(error)")

            // Fallback approach - find and activate settings window directly
            for window in NSApplication.shared.windows {
                if window.title == "Settings" {
                    window.makeKeyAndOrderFront(nil)
                    NSApp.activate(ignoringOtherApps: true)
                    return
                }
            }
        }
    }
}
