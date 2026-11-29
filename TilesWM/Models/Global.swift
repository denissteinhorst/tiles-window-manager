// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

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
    var deactivationKey: UtilityKey?
    // The effective utility key, considering profile overrides (runtime only, not persisted)
    var effectiveUtilityKey: UtilityKey
    var isUtilityKeyPressed: Bool
    var isDeactivationKeyPressed: Bool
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
    deactivationKey: UtilityKey? = nil,
    effectiveUtilityKey: UtilityKey? = nil,
    isUtilityKeyPressed: Bool = false,
    isDeactivationKeyPressed: Bool = false,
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
    self.deactivationKey = deactivationKey
        self.effectiveUtilityKey = effectiveUtilityKey ?? utilityKey
        self.isUtilityKeyPressed = isUtilityKeyPressed
    self.isDeactivationKeyPressed = isDeactivationKeyPressed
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
    case deactivationKey
        case isUtilityKeyPressed
    case isDeactivationKeyPressed
        case hasAccessibilityPerm
        case debounceDelay
    case previousProfileShortcut
    case nextProfileShortcut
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
    self.deactivationKey = try container.decodeIfPresent(UtilityKey.self, forKey: .deactivationKey)
        // effectiveUtilityKey is runtime only, initialize from utilityKey
        self.effectiveUtilityKey = self.utilityKey
        self.isUtilityKeyPressed = try container.decodeIfPresent(Bool.self, forKey: .isUtilityKeyPressed) ?? false
    self.isDeactivationKeyPressed = try container.decodeIfPresent(Bool.self, forKey: .isDeactivationKeyPressed) ?? false
        self.hasAccessibilityPerm = try container.decodeIfPresent(Bool.self, forKey: .hasAccessibilityPerm) ?? false
        let delay = try container.decodeIfPresent(Double.self, forKey: .debounceDelay) ?? 0.50
        self.debounceDelay = min(max(delay, 0.0), 1.00)
    self.previousProfileShortcut = try container.decodeIfPresent(KeyboardShortcut.self, forKey: .previousProfileShortcut)
    self.nextProfileShortcut = try container.decodeIfPresent(KeyboardShortcut.self, forKey: .nextProfileShortcut)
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
    try container.encodeIfPresent(deactivationKey, forKey: .deactivationKey)
        try container.encode(isUtilityKeyPressed, forKey: .isUtilityKeyPressed)
    try container.encode(isDeactivationKeyPressed, forKey: .isDeactivationKeyPressed)
        try container.encode(hasAccessibilityPerm, forKey: .hasAccessibilityPerm)
        try container.encode(debounceDelay, forKey: .debounceDelay)
    try container.encode(previousProfileShortcut, forKey: .previousProfileShortcut)
    try container.encode(nextProfileShortcut, forKey: .nextProfileShortcut)
        try container.encode(language, forKey: .language)
        // Intentionally do not encode legacy key
    }
}
