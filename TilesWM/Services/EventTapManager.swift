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
    private var isCapturingProfileManagerShortcut = false
    private var isCapturingGeneralSettingsShortcut = false

    private var isCapturingAnyShortcut: Bool {
        isCapturingProfileManagerShortcut || isCapturingGeneralSettingsShortcut
    }

    // Track the actual state of the key separately from the UI state
    private var isUtilityKeyPhysicallyPressed = false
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

        switch type {
        case .keyDown:
            guard !isCapturingAnyShortcut else { break }

            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let eventModifierFlags = NSEvent.ModifierFlags(rawValue: UInt(event.flags.rawValue))
            let flags = eventModifierFlags.intersection([.command, .shift, .option, .control])

            var handledShortcut = false

            if let shortcut = globalStore.global.profileManagerShortcut,
               keyCode == shortcut.keyCode,
               flags == shortcut.modifiers {
                handledShortcut = true
                DispatchQueue.main.async {
                    let settingsWindow = NSApp.windows.first { $0.title == Theme.Window.settings.title }
                    let isVisible = settingsWindow?.isVisible == true
                    if isVisible {
                        if SettingsViewController.currentSelectedTab != .profiles {
                            NotificationCenter.default.post(name: .switchSettingsTab, object: nil, userInfo: ["tab": SettingsTab.profiles.rawValue])
                            self.debugStore.addMessage(
                                source: "EventTapManager",
                                message: "Profiles tab switched via shortcut \(shortcut.displayString)",
                                group: "Shortcut"
                            )
                        } else {
                            self.debugStore.addMessage(
                                source: "EventTapManager",
                                message: "Shortcut \(shortcut.displayString) pressed; already on Profiles tab (no action)",
                                group: "Shortcut"
                            )
                        }
                        settingsWindow?.makeKeyAndOrderFront(nil)
                        NSApp.activate(ignoringOtherApps: true)
                    } else {
                        do {
                            try SettingsViewController.shared.showWindow(initialTab: .profiles)
                            NSApp.activate(ignoringOtherApps: true)
                            self.debugStore.addMessage(
                                source: "EventTapManager",
                                message: settingsWindow == nil ? "Settings (Profiles tab) opened via shortcut \(shortcut.displayString)" : "Settings window was not visible; recreated via shortcut \(shortcut.displayString)",
                                group: "Shortcut"
                            )
                        } catch {
                            self.debugStore.addMessage(
                                source: "EventTapManager",
                                message: "Failed to open Settings (Profiles tab) via shortcut: \(error.localizedDescription)",
                                group: "Error"
                            )
                        }
                    }
                }
            }

            if !handledShortcut,
               let shortcut = globalStore.global.generalSettingsShortcut,
               keyCode == shortcut.keyCode,
               flags == shortcut.modifiers {
                DispatchQueue.main.async {
                    let settingsWindow = NSApp.windows.first { $0.title == Theme.Window.settings.title }
                    let isVisible = settingsWindow?.isVisible == true
                    if isVisible {
                        if SettingsViewController.currentSelectedTab != .general {
                            NotificationCenter.default.post(name: .switchSettingsTab, object: nil, userInfo: ["tab": SettingsTab.general.rawValue])
                            self.debugStore.addMessage(
                                source: "EventTapManager",
                                message: "General tab switched via shortcut \(shortcut.displayString)",
                                group: "Shortcut"
                            )
                        } else {
                            self.debugStore.addMessage(
                                source: "EventTapManager",
                                message: "Shortcut \(shortcut.displayString) pressed; already on General tab (no action)",
                                group: "Shortcut"
                            )
                        }
                        settingsWindow?.makeKeyAndOrderFront(nil)
                        NSApp.activate(ignoringOtherApps: true)
                    } else {
                        do {
                            try SettingsViewController.shared.showWindow(initialTab: .general)
                            NSApp.activate(ignoringOtherApps: true)
                            self.debugStore.addMessage(
                                source: "EventTapManager",
                                message: settingsWindow == nil ? "Settings (General tab) opened via shortcut \(shortcut.displayString)" : "Settings window was not visible; recreated via shortcut \(shortcut.displayString)",
                                group: "Shortcut"
                            )
                        } catch {
                            self.debugStore.addMessage(
                                source: "EventTapManager",
                                message: "Failed to open Settings (General tab) via shortcut: \(error.localizedDescription)",
                                group: "Error"
                            )
                        }
                    }
                }
            }
            break
        case .flagsChanged:
            let flags = event.flags
            let utilityKey = globalStore.global.utilityKey

            // Get the raw key code to differentiate between left and right modifiers
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

            // Check for the specific utility key
            let isPressed = switch utilityKey {
                case .leftShift: flags.contains(.maskShift) && keyCode == 56
                case .rightShift: flags.contains(.maskShift) && keyCode == 60
                case .leftCommand: flags.contains(.maskCommand) && keyCode == 55
                case .rightCommand: flags.contains(.maskCommand) && keyCode == 54
                case .leftOption: flags.contains(.maskAlternate) && keyCode == 58
                case .rightOption: flags.contains(.maskAlternate) && keyCode == 61
                case .leftControl: flags.contains(.maskControl) && keyCode == 59
                case .rightControl: flags.contains(.maskControl) && keyCode == 62
                case .fn: flags.contains(.maskSecondaryFn)
                case .rightMouseButton: type == .rightMouseDown
                case .centerMouseButton: type == .otherMouseDown && event.getIntegerValueField(.mouseEventButtonNumber) == 2
                case .mouseButton4: type == .otherMouseDown && event.getIntegerValueField(.mouseEventButtonNumber) == 3
                case .mouseButton5: type == .otherMouseDown && event.getIntegerValueField(.mouseEventButtonNumber) == 4
            }

            // Update the internal state of the key
            if isUtilityKeyPhysicallyPressed != isPressed {
                isUtilityKeyPhysicallyPressed = isPressed
                // Handle the key event with debounce
                handleUtilityKeyEvent(isPressed: isPressed)
            }

        case .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp:
            let utilityKey = globalStore.global.utilityKey
            let buttonNumber = event.getIntegerValueField(.mouseEventButtonNumber)

            let isPressed = switch (utilityKey, type, buttonNumber) {
            case (.rightMouseButton, .rightMouseDown, _),
                 (.centerMouseButton, .otherMouseDown, 2),
                 (.mouseButton4, .otherMouseDown, 3),
                 (.mouseButton5, .otherMouseDown, 4):
                true
            case (.rightMouseButton, .rightMouseUp, _),
                 (.centerMouseButton, .otherMouseUp, 2),
                 (.mouseButton4, .otherMouseUp, 3),
                 (.mouseButton5, .otherMouseUp, 4):
                false
            default:
                isUtilityKeyPhysicallyPressed
            }

            // Update the internal state of the key
            if isUtilityKeyPhysicallyPressed != isPressed {
                isUtilityKeyPhysicallyPressed = isPressed
                // Handle the key event with debounce
                handleUtilityKeyEvent(isPressed: isPressed)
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
    func beginProfileManagerShortcutCapture() {
        isCapturingProfileManagerShortcut = true
    }

    func endProfileManagerShortcutCapture() {
        isCapturingProfileManagerShortcut = false
    }

    func beginGeneralSettingsShortcutCapture() {
        isCapturingGeneralSettingsShortcut = true
    }

    func endGeneralSettingsShortcutCapture() {
        isCapturingGeneralSettingsShortcut = false
    }

    func isProfileManagerShortcutCaptureActive() -> Bool {
        isCapturingAnyShortcut
    }
}
