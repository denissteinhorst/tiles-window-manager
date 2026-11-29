// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Cocoa
import ApplicationServices

class WindowDragDetectionUtils {

    /// Gets the position of the currently focused window
    /// - Parameter pid: Process identifier of the application
    /// - Returns: Window position as CGPoint, or nil if not available
    static func getFocusedWindowPosition(for pid: pid_t) -> CGPoint? {
        let appElement = AXUIElementCreateApplication(pid)
        var windowElement: CFTypeRef?

        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &windowElement) == .success,
              let window = windowElement else {
            return nil
        }

        // Use the window reference directly with forced cast
        let axWindow = window as! AXUIElement

        var positionRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axWindow, kAXPositionAttribute as CFString, &positionRef) == .success,
              let positionValue = positionRef else {
            return nil
        }

        var position = CGPoint.zero
        AXValueGetValue(positionValue as! AXValue, .cgPoint, &position)
        return position
    }

    /// Gets the size of the currently focused window
    /// - Parameter pid: Process identifier of the application
    /// - Returns: Window size as CGSize, or nil if not available
    static func getFocusedWindowSize(for pid: pid_t) -> CGSize? {
        let appElement = AXUIElementCreateApplication(pid)
        var windowElement: CFTypeRef?

        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &windowElement) == .success,
              let window = windowElement else {
            return nil
        }

        // Use the window reference directly with forced cast
        let axWindow = window as! AXUIElement

        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axWindow, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let sizeValue = sizeRef else {
            return nil
        }

        var size = CGSize.zero
        AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        return size
    }

    /// Determines if a window position change exceeds the minimum threshold to be considered a drag
    /// - Parameters:
    ///   - oldPosition: Previous window position
    ///   - newPosition: Current window position
    ///   - threshold: Minimum change required (in points)
    /// - Returns: True if the position change exceeds the threshold
    static func isSignificantPositionChange(from oldPosition: CGPoint, to newPosition: CGPoint, threshold: CGFloat = 5.0) -> Bool {
        let deltaX = abs(newPosition.x - oldPosition.x)
        let deltaY = abs(newPosition.y - oldPosition.y)
        return deltaX > threshold || deltaY > threshold
    }
}
