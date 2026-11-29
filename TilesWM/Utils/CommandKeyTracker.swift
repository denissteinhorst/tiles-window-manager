// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

/// Shared tracker that listens to Command-key state changes exactly once and publishes updates.
final class CommandKeyTracker: ObservableObject {
    static let shared = CommandKeyTracker()

    @Published private(set) var isCommandPressed: Bool
    private var monitor: Any?

    private init() {
        isCommandPressed = NSEvent.modifierFlags.contains(.command)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChange(event)
            return event
        }
    }

    func setPressed(_ value: Bool) {
        if value != isCommandPressed {
            isCommandPressed = value
        }
    }

    func refreshFromCurrentFlags() {
        setPressed(NSEvent.modifierFlags.contains(.command))
    }

    private func handleFlagsChange(_ event: NSEvent) {
        setPressed(event.modifierFlags.contains(.command))
    }

    deinit {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
    }
}
