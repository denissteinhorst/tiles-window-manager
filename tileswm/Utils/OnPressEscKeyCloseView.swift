import AppKit

func onPressEscKeyCloseView(window: NSWindow, existingMonitor: Any?) -> Any? {
    if let monitor = existingMonitor {
        NSEvent.removeMonitor(monitor)
    }

    return NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
        if event.keyCode == 53 { // ESC key
            window.close()
            return nil
        }
        return event
    }
}
