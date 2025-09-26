import AppKit
import SwiftUI

/// Manages the status bar item & popover; supports left and right click to toggle.
final class StatusBarController: NSObject {
    static let shared = StatusBarController()

    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private var globalEventMonitor: Any?
    private var localEventMonitor: Any?

    private override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        popover = NSPopover()
        super.init()
        configureStatusItem()
        configurePopover()
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "rectangle.grid.2x2", accessibilityDescription: "TilesWM")
        button.target = self
        button.action = #selector(togglePopover(_:))
        // Allow both left & right mouse up to trigger action
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.toolTip = "TilesWM"
    }

    private func configurePopover() {
    popover.behavior = .transient
    // Disable animation so the menu appears instantly
    popover.animates = false
        let view = TrayMenuView()
            .environmentObject(GlobalStore.shared)
        popover.contentViewController = NSHostingController(rootView: view)
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popover.isShown { closePopover(sender) } else { showPopover(sender) }
    }

    private func showPopover(_ sender: Any?) {
        guard let button = statusItem.button, !popover.isShown else { return }
    // Use .minY (bottom edge) – .bottom does not exist on NSRectEdge
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        updateIcon(active: true)
        startEventMonitors()
    }

    private func closePopover(_ sender: Any?) {
        guard popover.isShown else { return }
        popover.performClose(sender)
        updateIcon(active: false)
        stopEventMonitors()
    }

    private func updateIcon(active: Bool) {
        let name = active ? "rectangle.grid.2x2.fill" : "rectangle.grid.2x2"
        statusItem.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "TilesWM")
    }

    private func startEventMonitors() {
        stopEventMonitors()
        globalEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closePopover(nil)
        }
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            if event.keyCode == 53 { // ESC
                self?.closePopover(nil)
                return nil
            }
            return event
        }
    }

    private func stopEventMonitors() {
        if let gm = globalEventMonitor { NSEvent.removeMonitor(gm) }
        if let lm = localEventMonitor { NSEvent.removeMonitor(lm) }
        globalEventMonitor = nil
        localEventMonitor = nil
    }
}
