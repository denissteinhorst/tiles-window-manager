// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit

/// Centralized local key event monitor so we only request an NSEvent monitor once.
final class LocalKeyEventCenter {
    static let shared = LocalKeyEventCenter()

    typealias Handler = (NSEvent) -> Bool

    private var monitor: Any?
    private var handlers: [UUID: Handler] = [:]

    private init() {}

    @discardableResult
    func addHandler(_ handler: @escaping Handler) -> UUID {
        assert(Thread.isMainThread, "LocalKeyEventCenter.addHandler must run on main thread")
        let id = UUID()
        handlers[id] = handler
        ensureMonitor()
        return id
    }

    func removeHandler(_ id: UUID) {
        assert(Thread.isMainThread, "LocalKeyEventCenter.removeHandler must run on main thread")
        handlers.removeValue(forKey: id)
        if handlers.isEmpty {
            tearDownMonitor()
        }
    }

    private func ensureMonitor() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.process(event)
        }
    }

    private func tearDownMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }

    private func process(_ event: NSEvent) -> NSEvent? {
        for handler in handlers.values {
            if handler(event) {
                return nil
            }
        }
        return event
    }
}
