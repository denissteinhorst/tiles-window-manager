// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import AppKit
import ApplicationServices

class DragDetectionTester {
    static let shared = DragDetectionTester()
    private let debugStore: DebugStore

    private init() {
        self.debugStore = DebugStore.shared
    }

    func runDiagnostics() {
        debugStore.addMessage(
            source: "DragDetectionTester",
            message: "Starting drag detection diagnostics...",
            group: "Debug"
        )

        // Test accessibility permissions
        let accessibilityEnabled = AXIsProcessTrusted()
        debugStore.addMessage(
            source: "DragDetectionTester",
            message: "Accessibility permissions: \(accessibilityEnabled ? "Enabled" : "Disabled")",
            group: "Debug"
        )

        // Test getting frontmost app
        if let frontmostApp = NSWorkspace.shared.frontmostApplication {
            debugStore.addMessage(
                source: "DragDetectionTester",
                message: "Frontmost app: \(frontmostApp.localizedName ?? "Unknown") (PID: \(frontmostApp.processIdentifier))",
                group: "Debug"
            )

            // Test getting window position
            let appRef = AXUIElementCreateApplication(frontmostApp.processIdentifier)
            var windowElement: CFTypeRef?
            let windowResult = AXUIElementCopyAttributeValue(appRef, kAXFocusedWindowAttribute as CFString, &windowElement)

            if windowResult == .success, let window = windowElement {
                debugStore.addMessage(
                    source: "DragDetectionTester",
                    message: "Successfully got window element",
                    group: "Debug"
                )

                // Use the window directly as AXUIElement without conditional cast
                let axWindow = window as! AXUIElement
                var positionRef: CFTypeRef?
                let positionResult = AXUIElementCopyAttributeValue(axWindow, kAXPositionAttribute as CFString, &positionRef)

                if positionResult == .success, let positionValue = positionRef {
                    // Use forced cast since we know it's an AXValue
                    var position = CGPoint.zero
                    AXValueGetValue(positionValue as! AXValue, .cgPoint, &position)
                    debugStore.addMessage(
                        source: "DragDetectionTester",
                        message: "Window position: (\(position.x), \(position.y))",
                        group: "Debug"
                    )
                } else {
                    debugStore.addMessage(
                        source: "DragDetectionTester",
                        message: "Failed to get position: Error \(positionResult)",
                        group: "Debug"
                    )
                }
            } else {
                debugStore.addMessage(
                    source: "DragDetectionTester",
                    message: "Failed to get window element: Error \(windowResult)",
                    group: "Debug"
                )
            }
        } else {
            debugStore.addMessage(
                source: "DragDetectionTester",
                message: "No frontmost application found",
                group: "Debug"
            )
        }

        debugStore.addMessage(
            source: "DragDetectionTester",
            message: "Diagnostics complete. Check logs for results.",
            group: "Debug"
        )
    }
}
