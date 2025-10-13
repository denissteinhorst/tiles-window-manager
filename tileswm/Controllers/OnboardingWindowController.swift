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
                title: "Create Your First Layout",
                imageName: "OnboardingProfiles",
                description: "Profiles define how TilesWM arranges windows on each monitor. Start by creating a profile and assigning tiles to build your ideal workspace.",
                buttonTitle: "Open Profiles",
                action: { [weak self] in
                    self?.openSettings(tab: .profiles)
                }
            ),
            OnboardingCardContent(
                title: "Configure Shortcuts",
                imageName: "OnboardingShortcuts",
                description: "Assign keyboard or mouse activation shortcuts to toggle TilesWM quickly. Customize the utility key and profile manager shortcuts for fast access.",
                buttonTitle: "Open General Settings",
                action: { [weak self] in
                    self?.openSettings(tab: .general)
                }
            ),
            OnboardingCardContent(
                title: "Explore Documentation",
                imageName: "OnboardingDocs",
                description: "Learn more about advanced layouts, automation, and backup options inside the TilesWM documentation portal.",
                buttonTitle: "Open Docs",
                action: { [weak self] in
                    self?.openDocumentation()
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
