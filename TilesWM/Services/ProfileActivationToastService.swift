import SwiftUI
import AppKit

/// Lightweight toast that appears on the user's current display when a profile activates.
final class ProfileActivationToastService {
    static let shared = ProfileActivationToastService()

    private var window: NSWindow?
    private var hideWorkItem: DispatchWorkItem?

    private init() {}

    func show(profileName: String) {
        DispatchQueue.main.async {
            self.hideWorkItem?.cancel()

            let toastWindow = self.window ?? self.makeWindow()
            self.window = toastWindow

            let view = ProfileActivationToastView(profileName: profileName)
            let hostingView = NSHostingView(rootView: view)
            hostingView.frame = NSRect(origin: .zero, size: view.intrinsicContentSize())
            toastWindow.contentView = hostingView

            self.positionToastWindow(toastWindow, with: hostingView.frame.size)

            toastWindow.alphaValue = 0
            toastWindow.orderFrontRegardless()

            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                toastWindow.animator().alphaValue = 1
            }

            let workItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.22
                    toastWindow.animator().alphaValue = 0
                } completionHandler: {
                    toastWindow.orderOut(nil)
                    self.hideWorkItem = nil
                }
            }
            self.hideWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: workItem)
        }
    }

    private func makeWindow() -> NSWindow {
        let window = NSPanel(contentRect: .zero, styleMask: [], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.ignoresMouseEvents = true
        window.level = .statusBar
        window.collectionBehavior = [.transient, .canJoinAllSpaces, .ignoresCycle]
        window.animationBehavior = .utilityWindow
        return window
    }

    private func positionToastWindow(_ window: NSWindow, with size: CGSize) {
        guard let screen = currentScreen() else { return }
        let margin: CGFloat = 28
        let originX = screen.visibleFrame.maxX - size.width - margin
        let originY = screen.visibleFrame.maxY - size.height - margin
        window.setFrame(NSRect(x: originX, y: originY, width: size.width, height: size.height), display: true)
    }

    private func currentScreen() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        let flippedLocation = NSPoint(x: mouseLocation.x, y: mouseLocation.y)
        return NSScreen.screens.first { NSMouseInRect(flippedLocation, $0.frame, false) } ?? NSScreen.main
    }
}

private struct ProfileActivationToastView: View {
    let profileName: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "rectangle.split.3x3")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white)

            VStack(alignment: .leading, spacing: 4) {
                Text(LocalizationService.shared.string("notifications.profile_activated"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                Text(profileName)
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.9))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(.black.opacity(0.7))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(.white.opacity(0.12), lineWidth: 1)
        )
    }

    func intrinsicContentSize() -> CGSize {
        let controller = NSHostingController(rootView: self)
        return controller.view.fittingSize
    }
}
