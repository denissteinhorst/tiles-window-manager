// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

final class OnboardingWindowController: BaseWindowController {
    static let shared = OnboardingWindowController()

    private let debugStore = DebugStore.shared
    private var hasPresentedThisSession = false
    private var hostingView: NSHostingView<OnboardingView>?
    private let focusModel = OnboardingFocusModel()

    private init() {
        super.init(windowType: .onboarding)
    }

    func showIfNeededForEmptyProfiles() {
        guard !GlobalStore.shared.suppressOnboarding else { return }
        guard !hasPresentedThisSession else { return }
        do {
            try showWindow()
            hasPresentedThisSession = true
        } catch {
            debugStore.addMessage(
                source: "Onboarding",
                message: "Failed to present onboarding window: \(error.localizedDescription)",
                group: "Error"
            )
        }
    }

    func showWindow() throws {
        let view = OnboardingView(focusModel: focusModel, onCloseRequested: { [weak self] in
            self?.closeWindow()
        })
        let hostingView = NSHostingView(rootView: view)
        self.hostingView = hostingView

        try super.showWindow(
            width: Theme.Window.onboarding.width,
            height: Theme.Window.onboarding.height,
            title: Theme.Window.onboarding.title,
            view: hostingView
        )
        hasPresentedThisSession = true
    }

    func closeWindow() {
        guard let window = currentWindow else { return }
        window.performClose(nil)
    }

    override func windowFocusChanged(isFocused: Bool) {
        // Update SwiftUI view with focus state so it can mute visuals when unfocused
        focusModel.isFocused = isFocused
    }
}
