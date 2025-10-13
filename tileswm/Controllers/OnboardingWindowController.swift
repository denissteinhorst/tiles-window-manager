import SwiftUI
import AppKit

final class OnboardingWindowController: BaseWindowController {
    static let shared = OnboardingWindowController()

    private let debugStore = DebugStore.shared
    private var hasPresentedThisSession = false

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
        let view = OnboardingView(onCloseRequested: { [weak self] in
            self?.closeWindow()
        })
        let hostingView = NSHostingView(rootView: view)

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

}
