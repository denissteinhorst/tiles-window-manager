import Foundation
import AppKit

struct Global: Codable, Equatable {
    static func isDebugMode() -> Bool {
        #if DEBUG
            return true
        #else
            return false
        #endif
    }

    var isDebug: Bool
    var currentMonitorName: String
    var currentActiveProfile: String?
    var activeWindowPid: String?
    var activeWindowTitle: String?
    var isMouseDown: Bool
    var isDragging: Bool
    var utilityKey: UtilityKey
    var isUtilityKeyPressed: Bool
    var hasAccessibilityPerm: Bool
    var debounceDelay: Double
    // Optional keyboard shortcut to open the profile manager/editor window
    var profileManagerShortcut: ProfileManagerShortcut?
    // User selected language (UI preference)
    var language: Language? // Optional for backward compatibility with older saved globals

    init(
        isDebug: Bool? = nil,
        currentMonitorName: String = "",
        currentActiveProfile: String? = "",
        activeWindowPid: String? = "",
        activeWindowTitle: String? = "",
        isMouseDown: Bool = false,
        isDragging: Bool = false,
        utilityKey: UtilityKey = .leftShift,
        isUtilityKeyPressed: Bool = false,
        hasAccessibilityPerm: Bool = false,
        debounceDelay: Double = 0.50,
        language: Language? = .english
    ) {
        self.isDebug = isDebug ?? Self.isDebugMode()
        self.currentMonitorName = currentMonitorName
        self.currentActiveProfile = currentActiveProfile
        self.activeWindowPid = activeWindowPid
        self.activeWindowTitle = activeWindowTitle
        self.isMouseDown = isMouseDown
        self.isDragging = isDragging
        self.utilityKey = utilityKey
        self.isUtilityKeyPressed = isUtilityKeyPressed
        self.hasAccessibilityPerm = hasAccessibilityPerm
        self.debounceDelay = min(max(debounceDelay, 0.0), 1.00)
        self.profileManagerShortcut = nil
        self.language = language
    }
}
