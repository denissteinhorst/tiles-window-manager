import SwiftUI
import AppKit
import UniformTypeIdentifiers

final class SettingsViewController: BaseWindowController {
    static let shared = SettingsViewController()
    // Tracks the live selected tab inside SettingsView (updated via state changes)
    static var currentSelectedTab: SettingsTab? = nil
    private var didAutoExpand = false

    private init() {
        super.init(windowType: .settings)
    }

    func showWindow(initialTab: SettingsTab? = nil) throws {
        let settingsView = SettingsView(profileController: ProfileListViewController.shared, initialTab: initialTab)
        let hostingView = NSHostingView(rootView: settingsView)

        try super.showWindow(
            width: Theme.Window.settings.width,
            height: Theme.Window.settings.height,
            title: Theme.Window.settings.title,
            view: hostingView
        )

        // After initial presentation, adjust the max height to content (async to allow layout pass)
        // Attempt auto expansion shortly after initial render
        // Faster initial expansion
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
            self?.autoExpandToFitContent(requestSecondPass: true)
        }
    }
    private func autoExpandToFitContent(requestSecondPass: Bool = false) {
        guard !didAutoExpand, let window = currentWindow else { return }
        guard let view = window.contentViewController?.view else { return }

        view.layoutSubtreeIfNeeded()
        let fitting = view.fittingSize.height
        // Increased allowance so content + padding + any latent layout fits
        let headerAllowance: CGFloat = 90
        let desired = fitting + headerAllowance
        let screenVisible = window.screen?.visibleFrame.height ?? desired
        let finalHeight = min(desired, screenVisible - 32) // slightly smaller margin

        if finalHeight > window.frame.height + 4 { // smaller threshold so it expands more willingly
            var frame = window.frame
            let delta = finalHeight - frame.height
            frame.size.height = finalHeight
            frame.origin.y -= delta // keep top edge position visually stable
            window.setFrame(frame, display: true, animate: false) // no animation for snappy behavior
        }

        if requestSecondPass {
            // Schedule a refinement pass after other async layout (e.g., dynamic text) finishes
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                // Only run if we still haven't finalized
                guard let self, !self.didAutoExpand else { return }
                self.autoExpandToFitContent(requestSecondPass: false)
            }
        } else {
            didAutoExpand = true
        }
    }

    deinit {
        // No observers to remove now
    }
}
