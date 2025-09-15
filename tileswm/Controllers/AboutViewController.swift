import SwiftUI
import AppKit

enum AboutWindowError: Error {
    case windowCreationFailed
    case invalidURL
    case screenNotAvailable
}

final class AboutWindowController: BaseWindowController {
    static let shared = AboutWindowController()

    private init() {
        super.init(windowType: .about)
    }

    func showWindow() throws {
        let view = AboutView(profileController: ProfileListViewController.shared)
        let hostingView = NSHostingView(rootView: view)

        try super.showWindow(
            width: Theme.Window.about.width,
            height: Theme.Window.about.height,
            title: Theme.Window.about.title,
            view: hostingView
        )
    }
}
