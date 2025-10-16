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

    // Advanced debug mode (verbose logging)
    var isAdvancedDebugEnabled: Bool
    // Basic debugging mode (controls visibility of Debug tab). Optional for backward compatibility; treat nil as false.
    var isBasicDebugEnabled: Bool?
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
    // Optional keyboard shortcuts for cycling through profiles
    var previousProfileShortcut: KeyboardShortcut?
    var nextProfileShortcut: KeyboardShortcut?
    // User selected language (UI preference)
    var language: Language? // Optional for backward compatibility with older saved globals

    init(
    isAdvancedDebugEnabled: Bool? = nil,
    isBasicDebugEnabled: Bool? = false,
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
    previousProfileShortcut: KeyboardShortcut? = nil,
    nextProfileShortcut: KeyboardShortcut? = nil,
        language: Language? = DefaultConfiguration.language
    ) {
    self.isAdvancedDebugEnabled = isAdvancedDebugEnabled ?? Self.isDebugMode()
    self.isBasicDebugEnabled = isBasicDebugEnabled ?? false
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
    self.previousProfileShortcut = previousProfileShortcut
    self.nextProfileShortcut = nextProfileShortcut
        self.language = language
    }
    // Custom CodingKeys to allow backward compatibility (legacy key: isDebug)
    enum CodingKeys: String, CodingKey {
        case isAdvancedDebugEnabled
        case isBasicDebugEnabled
        case currentMonitorName
        case currentActiveProfile
        case activeWindowPid
        case activeWindowTitle
        case isMouseDown
        case isDragging
        case utilityKey
        case isUtilityKeyPressed
        case hasAccessibilityPerm
        case debounceDelay
        case previousProfileShortcut
        case nextProfileShortcut
        // Legacy
        case profileManagerShortcut
        case generalSettingsShortcut
        case language
        // Legacy
        case isDebug
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Try new key first, else fallback to legacy
        if let advanced = try container.decodeIfPresent(Bool.self, forKey: .isAdvancedDebugEnabled) {
            self.isAdvancedDebugEnabled = advanced
        } else if let legacy = try container.decodeIfPresent(Bool.self, forKey: .isDebug) {
            self.isAdvancedDebugEnabled = legacy
        } else {
            self.isAdvancedDebugEnabled = Self.isDebugMode()
        }
        self.isBasicDebugEnabled = try container.decodeIfPresent(Bool.self, forKey: .isBasicDebugEnabled) ?? false
        self.currentMonitorName = try container.decodeIfPresent(String.self, forKey: .currentMonitorName) ?? ""
        self.currentActiveProfile = try container.decodeIfPresent(String.self, forKey: .currentActiveProfile) ?? ""
        self.activeWindowPid = try container.decodeIfPresent(String.self, forKey: .activeWindowPid) ?? ""
        self.activeWindowTitle = try container.decodeIfPresent(String.self, forKey: .activeWindowTitle) ?? ""
        self.isMouseDown = try container.decodeIfPresent(Bool.self, forKey: .isMouseDown) ?? false
        self.isDragging = try container.decodeIfPresent(Bool.self, forKey: .isDragging) ?? false
        self.utilityKey = try container.decodeIfPresent(UtilityKey.self, forKey: .utilityKey) ?? .leftShift
        self.isUtilityKeyPressed = try container.decodeIfPresent(Bool.self, forKey: .isUtilityKeyPressed) ?? false
        self.hasAccessibilityPerm = try container.decodeIfPresent(Bool.self, forKey: .hasAccessibilityPerm) ?? false
        let delay = try container.decodeIfPresent(Double.self, forKey: .debounceDelay) ?? 0.50
        self.debounceDelay = min(max(delay, 0.0), 1.00)
        let decodedPreviousShortcut = try container.decodeIfPresent(KeyboardShortcut.self, forKey: .previousProfileShortcut)
        let legacyPreviousShortcut = try container.decodeIfPresent(KeyboardShortcut.self, forKey: .generalSettingsShortcut)
        self.previousProfileShortcut = decodedPreviousShortcut ?? legacyPreviousShortcut

        let decodedNextShortcut = try container.decodeIfPresent(KeyboardShortcut.self, forKey: .nextProfileShortcut)
        let legacyNextShortcut = try container.decodeIfPresent(KeyboardShortcut.self, forKey: .profileManagerShortcut)
        self.nextProfileShortcut = decodedNextShortcut ?? legacyNextShortcut
        self.language = try container.decodeIfPresent(Language.self, forKey: .language) ?? .english
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(isAdvancedDebugEnabled, forKey: .isAdvancedDebugEnabled)
        try container.encode(isBasicDebugEnabled, forKey: .isBasicDebugEnabled)
        try container.encode(currentMonitorName, forKey: .currentMonitorName)
        try container.encode(currentActiveProfile, forKey: .currentActiveProfile)
        try container.encode(activeWindowPid, forKey: .activeWindowPid)
        try container.encode(activeWindowTitle, forKey: .activeWindowTitle)
        try container.encode(isMouseDown, forKey: .isMouseDown)
        try container.encode(isDragging, forKey: .isDragging)
        try container.encode(utilityKey, forKey: .utilityKey)
        try container.encode(isUtilityKeyPressed, forKey: .isUtilityKeyPressed)
        try container.encode(hasAccessibilityPerm, forKey: .hasAccessibilityPerm)
        try container.encode(debounceDelay, forKey: .debounceDelay)
    try container.encode(previousProfileShortcut, forKey: .previousProfileShortcut)
    try container.encode(nextProfileShortcut, forKey: .nextProfileShortcut)
        try container.encode(language, forKey: .language)
        // Intentionally do not encode legacy key
    }
}
