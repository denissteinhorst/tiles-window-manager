// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import CoreGraphics
import ApplicationServices
import AppKit
import Carbon
import Quartz

class EventTapManager {
    static let shared = EventTapManager()
    private let globalStore: GlobalStore
    private let debugStore: DebugStore
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isRunning = false
    private var utilityKeyDebounceTimer: Timer?
    private let windowObserver = WindowObserver.shared
    // Suppress shortcuts while the user is recording a new one
    private var isCapturingPreviousProfileShortcut = false
    private var isCapturingNextProfileShortcut = false

    private var isCapturingAnyShortcut: Bool {
        isCapturingPreviousProfileShortcut || isCapturingNextProfileShortcut
    }

    // Track the actual state of the key separately from the UI state
    private var isUtilityKeyPhysicallyPressed = false
    private var isDeactivationKeyPhysicallyPressed = false
    // Track primary mouse button state to infer dragging as a fallback
    private var isLeftMouseDown = false

    private init() {
        self.globalStore = GlobalStore.shared
        self.debugStore = DebugStore.shared

        // Listen for debounce time changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDebounceTimeChanged),
            name: NSNotification.Name("DebounceTimeChanged"),
            object: nil
        )
    }

    @objc private func handleDebounceTimeChanged() {
        // If the key is currently released but the UI shows pressed due to debounce
        if !isUtilityKeyPhysicallyPressed && globalStore.global.isUtilityKeyPressed && utilityKeyDebounceTimer != nil {
            // Cancel existing timer
            utilityKeyDebounceTimer?.invalidate()

            // Set a new timer with updated debounce time
            let debounceTime = globalStore.global.debounceDelay
            if debounceTime > 0 {
                utilityKeyDebounceTimer = Timer.scheduledTimer(withTimeInterval: debounceTime, repeats: false) { [weak self] _ in
                    guard let self = self else { return }
                    self.globalStore.updateUtilityKeyPressed(false)
                    self.utilityKeyDebounceTimer = nil

                    if self.globalStore.global.isAdvancedDebugEnabled {
                        self.debugStore.addMessage(
                            source: "EventTapManager",
                            message: "Utility key released after \(debounceTime)s debounce",
                            group: "Debug"
                        )
                    }
                }
            } else {
                // No debounce, update immediately
                globalStore.updateUtilityKeyPressed(false)
                utilityKeyDebounceTimer = nil
            }
        }
    }

    func startEventTap() {
        guard !isRunning else {
            debugStore.addMessage(
                source: "EventTapManager",
                message: "Event tap already running",
                group: "Info"
            )
            return
        }

        stopEventTap()  // Clean up any existing tap
        createEventTap()
    }

    private func createEventTap() {
        // Break down event mask creation into individual components
        let flagsChangedMask = CGEventMask(1 << CGEventType.flagsChanged.rawValue)
        let keyDownMask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let mouseDownMask = CGEventMask(1 << CGEventType.leftMouseDown.rawValue)
        let mouseDraggedMask = CGEventMask(1 << CGEventType.leftMouseDragged.rawValue)
        let mouseUpMask = CGEventMask(1 << CGEventType.leftMouseUp.rawValue)
        // Remove mouseMovedMask to reduce event processing load
        // let mouseMovedMask = CGEventMask(1 << CGEventType.mouseMoved.rawValue)
        // Add new mouse button masks
        let rightMouseDownMask = CGEventMask(1 << CGEventType.rightMouseDown.rawValue)
        let rightMouseUpMask = CGEventMask(1 << CGEventType.rightMouseUp.rawValue)
        let otherMouseDownMask = CGEventMask(1 << CGEventType.otherMouseDown.rawValue)
        let otherMouseUpMask = CGEventMask(1 << CGEventType.otherMouseUp.rawValue)

        // Combine masks using bitwise OR - removed mouseMovedMask
    let eventMask = flagsChangedMask | keyDownMask | mouseDownMask | mouseDraggedMask | mouseUpMask |
                       rightMouseDownMask | rightMouseUpMask | otherMouseDownMask | otherMouseUpMask

    // Pass unretained self pointer to avoid leaking; we don't rely on this for lifecycle
    let selfPointer = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())

        eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,  // Safety: Only listen, never modify
            eventsOfInterest: eventMask,
            callback: { proxy, type, event, refcon in
                guard let refcon = refcon else {
                    return Unmanaged.passUnretained(event)
                }

                let manager = Unmanaged<EventTapManager>.fromOpaque(refcon).takeUnretainedValue()

                // Safety: Always pass through the event first
                let result = Unmanaged.passUnretained(event)
                manager.handleEvent(type: type, event: event)
                return result
            },
            userInfo: selfPointer
        )

        guard let eventTap = eventTap else {
            debugStore.addMessage(
                source: "EventTapManager",
                message: "Failed to create event tap",
                group: "Error"
            )
            return
        }

        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        guard let runLoopSource = runLoopSource else {
            debugStore.addMessage(
                source: "EventTapManager",
                message: "Failed to create run loop source",
                group: "Error"
            )
            return
        }

        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
        isRunning = true

        debugStore.addMessage(
            source: "EventTapManager",
            message: "EventTapManager started successfully - monitoring events",
            group: "Informal"
        )
    }

    private func handleEvent(type: CGEventType, event: CGEvent) {
        // If the system temporarily disabled our event tap, re-enable it immediately
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
                if globalStore.global.isAdvancedDebugEnabled {
                    debugStore.addMessage(
                        source: "EventTapManager",
                        message: "Event tap re-enabled after being disabled by \(type == .tapDisabledByTimeout ? "timeout" : "user input")",
                        group: "Debug"
                    )
                }
            } else {
                // Fallback: recreate the tap if it was torn down
                if globalStore.global.isAdvancedDebugEnabled {
                    debugStore.addMessage(
                        source: "EventTapManager",
                        message: "Event tap was nil after disabled callback; recreating tap",
                        group: "Debug"
                    )
                }
                stopEventTap()
                startEventTap()
            }
            return
        }
        // Safety check: If we don't have accessibility permission, stop monitoring immediately
        guard AXIsProcessTrusted() else {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.globalStore.updateAccessibilityPermission(false)
                self.stopEventTap()
                // Only log if debug mode is enabled to prevent spam
                if self.globalStore.global.isAdvancedDebugEnabled {
                    self.debugStore.addMessage(
                        source: "EventTapManager",
                        message: "Lost accessibility permission - stopping event tap",
                        group: "Error"
                    )
                }
            }
            return
        }

        let utilityKey = globalStore.global.effectiveUtilityKey
        let utilityMode = UtilityKeyBehavior.mode(for: utilityKey)
        let deactivationKey = globalStore.global.deactivationKey

        if deactivationKey == nil && isDeactivationKeyPhysicallyPressed {
            handleDeactivationKeyPhysicalState(false)
        }

        if !utilityMode.requiresPhysicalInput {
            handleUtilityKeyPhysicalState(true)
        }

        switch type {
        case .keyDown:
            guard !isCapturingAnyShortcut else { break }

            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let eventModifierFlags = NSEvent.ModifierFlags(rawValue: UInt(event.flags.rawValue))
            let flags = eventModifierFlags.intersection([.command, .shift, .option, .control])

            var handledShortcut = false

            if let shortcut = globalStore.global.nextProfileShortcut,
               keyCode == shortcut.keyCode,
               flags == shortcut.modifiers {
                handledShortcut = true
                DispatchQueue.main.async {
                    ProfileListViewController.shared.activateNextProfile()
                    self.debugStore.addMessage(
                        source: "EventTapManager",
                        message: "Next profile triggered via shortcut \(shortcut.displayString)",
                        group: "Shortcut"
                    )
                }
            }

            if !handledShortcut,
               let shortcut = globalStore.global.previousProfileShortcut,
               keyCode == shortcut.keyCode,
               flags == shortcut.modifiers {
                handledShortcut = true
                DispatchQueue.main.async {
                    ProfileListViewController.shared.activatePreviousProfile()
                    self.debugStore.addMessage(
                        source: "EventTapManager",
                        message: "Previous profile triggered via shortcut \(shortcut.displayString)",
                        group: "Shortcut"
                    )
                }
            }
            break
        case .flagsChanged:
            let flags = event.flags
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

            if let deactivationKey,
               let isPressed = modifierState(for: deactivationKey, flags: flags, keyCode: keyCode) {
                handleDeactivationKeyPhysicalState(isPressed)
            }

            if let isPressed = modifierState(for: utilityKey, flags: flags, keyCode: keyCode) {
                handleUtilityKeyPhysicalState(isPressed)
            }

        case .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp:
            let buttonNumber = event.getIntegerValueField(.mouseEventButtonNumber)
            if let deactivationKey,
               let isPressed = mouseState(for: deactivationKey, type: type, buttonNumber: buttonNumber) {
                handleDeactivationKeyPhysicalState(isPressed)
            }

            if let isPressed = mouseState(for: utilityKey, type: type, buttonNumber: buttonNumber) {
                handleUtilityKeyPhysicalState(isPressed)
            }

        case .leftMouseDown:
            // Track mouse down locally and via WindowObserver
            isLeftMouseDown = true
            DispatchQueue.main.async { [weak self] in
                self?.windowObserver.updateMouseDownState(true)
            }

        case .leftMouseUp:
            // Track mouse up locally and via WindowObserver and end any dragging
            isLeftMouseDown = false
            DispatchQueue.main.async { [weak self] in
                self?.windowObserver.updateMouseDownState(false)
                // Ensure dragging state resets promptly when mouse is released
                self?.globalStore.updateDraggingState(false)
            }

        case .mouseMoved, .leftMouseDragged:
            // Dragging is determined by WindowObserver via AX window movement.
            // We intentionally do nothing here to avoid false positives when moving the cursor
            // with the mouse button down but without dragging a window.
            break

        default:
            break
        }
    }

    func stopEventTap() {
        guard isRunning else { return }

        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }

        if let runLoopSource = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        }

        self.eventTap = nil
        self.runLoopSource = nil
        isRunning = false

        utilityKeyDebounceTimer?.invalidate()
        utilityKeyDebounceTimer = nil
        isUtilityKeyPhysicallyPressed = false

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.windowObserver.updateMouseDownState(false)
            self.globalStore.updateUtilityKeyPressed(false)
            self.debugStore.addMessage(
                source: "EventTapManager",
                message: "Event tap stopped and states reset",
                group: "Info"
            )
        }
    }

    // MARK: - Utility helpers
    func getCurrentCursorPosition() -> CursorPosition {
        guard let event = CGEvent(source: nil) else {
            // Fallback: return a default value if CGEvent creation fails
            return CursorPosition(x: 0, y: 0)
        }

        let mouseLocation = event.location
        return CursorPosition(
            x: Int(mouseLocation.x),
            y: Int(mouseLocation.y)
        )
    }

    func handleUtilityKeyEvent(isPressed: Bool) {
        guard UtilityKeyBehavior.mode(for: globalStore.global.effectiveUtilityKey).requiresPhysicalInput else {
            if !globalStore.global.isUtilityKeyPressed {
                globalStore.updateUtilityKeyPressed(true)
            }
            return
        }
        // If key is pressed, update immediately
        if isPressed {
            if !globalStore.global.isUtilityKeyPressed {
                globalStore.updateUtilityKeyPressed(true)
            }
            // Cancel any pending "key up" timers
            utilityKeyDebounceTimer?.invalidate()
            utilityKeyDebounceTimer = nil

            if globalStore.global.isAdvancedDebugEnabled {
                debugStore.addMessage(
                    source: "EventTapManager",
                    message: "Utility key pressed",
                    group: "Debug"
                )
            }
        } else {
            // When key is released, check if we need to debounce
            let debounceTime = globalStore.global.debounceDelay

            // Cancel existing timer if there is one
            utilityKeyDebounceTimer?.invalidate()

            if debounceTime > 0 {
                // Create a debounce timer
                utilityKeyDebounceTimer = Timer.scheduledTimer(withTimeInterval: debounceTime, repeats: false) { [weak self] _ in
                    guard let self = self else { return }
                    self.globalStore.updateUtilityKeyPressed(false)
                    self.utilityKeyDebounceTimer = nil

                    if self.globalStore.global.isAdvancedDebugEnabled {
                        self.debugStore.addMessage(
                            source: "EventTapManager",
                            message: "Utility key released after \(debounceTime)s debounce",
                            group: "Debug"
                        )
                    }
                }

                if globalStore.global.isAdvancedDebugEnabled {
                    debugStore.addMessage(
                        source: "EventTapManager",
                        message: "Utility key release debounced for \(debounceTime)s",
                        group: "Debug"
                    )
                }
            } else {
                // No debounce, update immediately
                globalStore.updateUtilityKeyPressed(false)

                if globalStore.global.isAdvancedDebugEnabled {
                    debugStore.addMessage(
                        source: "EventTapManager",
                        message: "Utility key released immediately (no debounce)",
                        group: "Debug"
                    )
                }
            }
        }
    }

    private func modifierState(for key: UtilityKey, flags: CGEventFlags, keyCode: Int64) -> Bool? {
        let code = Int(keyCode)
        switch key {
        case .alwaysActiveMode:
            return true
        case .leftShift:
            return flags.contains(.maskShift) && code == 56
        case .rightShift:
            return flags.contains(.maskShift) && code == 60
        case .leftCommand:
            return flags.contains(.maskCommand) && code == 55
        case .rightCommand:
            return flags.contains(.maskCommand) && code == 54
        case .leftOption:
            return flags.contains(.maskAlternate) && code == 58
        case .rightOption:
            return flags.contains(.maskAlternate) && code == 61
        case .leftControl:
            return flags.contains(.maskControl) && code == 59
        case .rightControl:
            return flags.contains(.maskControl) && code == 62
        case .fn:
            return flags.contains(.maskSecondaryFn)
        case .rightMouseButton, .centerMouseButton, .mouseButton4, .mouseButton5:
            return nil
        }
    }

    private func mouseState(for key: UtilityKey, type: CGEventType, buttonNumber: Int64) -> Bool? {
        let button = Int(buttonNumber)
        switch (key, type, button) {
        case (.alwaysActiveMode, _, _):
            return true
        case (.rightMouseButton, .rightMouseDown, _),
             (.centerMouseButton, .otherMouseDown, 2),
             (.mouseButton4, .otherMouseDown, 3),
             (.mouseButton5, .otherMouseDown, 4):
            return true
        case (.rightMouseButton, .rightMouseUp, _),
             (.centerMouseButton, .otherMouseUp, 2),
             (.mouseButton4, .otherMouseUp, 3),
             (.mouseButton5, .otherMouseUp, 4):
            return false
        default:
            return nil
        }
    }

    private func handleUtilityKeyPhysicalState(_ isPressed: Bool) {
        let mode = UtilityKeyBehavior.mode(for: globalStore.global.effectiveUtilityKey)

        if !mode.requiresPhysicalInput {
            if isPressed {
                isUtilityKeyPhysicallyPressed = false
                handleUtilityKeyEvent(isPressed: true)
            }
            return
        }

        guard isUtilityKeyPhysicallyPressed != isPressed else { return }
        isUtilityKeyPhysicallyPressed = isPressed
        handleUtilityKeyEvent(isPressed: isPressed)
    }

    private func handleDeactivationKeyPhysicalState(_ isPressed: Bool) {
        guard isDeactivationKeyPhysicallyPressed != isPressed else { return }
        isDeactivationKeyPhysicallyPressed = isPressed
        globalStore.updateDeactivationKeyPressed(isPressed)
    }

    func cancelCurrentDebounce() {
        utilityKeyDebounceTimer?.invalidate()
        utilityKeyDebounceTimer = nil
        globalStore.updateUtilityKeyPressed(false)

        if globalStore.global.isAdvancedDebugEnabled {
            debugStore.addMessage(
                source: "EventTapManager",
                message: "Utility key debounce cancelled due to successful window resize",
                group: "Debug"
            )
        }
    }

    // MARK: - Shortcut capture control
    func beginPreviousProfileShortcutCapture() {
        isCapturingPreviousProfileShortcut = true
    }

    func endPreviousProfileShortcutCapture() {
        isCapturingPreviousProfileShortcut = false
    }

    func beginNextProfileShortcutCapture() {
        isCapturingNextProfileShortcut = true
    }

    func endNextProfileShortcutCapture() {
        isCapturingNextProfileShortcut = false
    }

    func isProfileCyclingShortcutCaptureActive() -> Bool {
        isCapturingAnyShortcut
    }
}
