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
        let cards = buildCardContent()
        let view = OnboardingView(cards: cards) { [weak self] in
            self?.closeWindow()
        }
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

    private func buildCardContent() -> [OnboardingCardContent] {
        return [
            OnboardingCardContent(
                title: "Grant Accessibility Access",
                imageName: "OnboardingAccess",
                description: "TilesWM needs Accessibility permission to move and arrange windows.",
                buttonTitle: "Grant Access",
                action: {
                    AccessibilityHelper.shared.requestAccessibilityPermissionAndOpenSettings()
                }
            )
        ]
    }

    private func openSettings(tab: SettingsTab) {
        do {
            try SettingsViewController.shared.showWindow(initialTab: tab)
        } catch {
            debugStore.addMessage(
                source: "Onboarding",
                message: "Unable to open settings (tab: \(tab.rawValue)): \(error.localizedDescription)",
                group: "Error"
            )
        }
    }

    private func openDocumentation() {
        guard let url = URL(string: "https://www.steinhorst.dev/tileswm") else { return }
        NSWorkspace.shared.open(url)
    }
}
