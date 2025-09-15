import AppKit

enum WindowError: Error {
    case screenNotAvailable
}

func centerWindowOnScreen(_ window: NSWindow) throws {
    guard let screen = NSScreen.main else {
        throw WindowError.screenNotAvailable
    }

    let screenRect = screen.visibleFrame
    let windowRect = window.frame

    let newX = screenRect.midX - windowRect.width / 2
    let newY = screenRect.midY - windowRect.height / 2

    window.setFrameOrigin(NSPoint(x: newX, y: newY))
}
