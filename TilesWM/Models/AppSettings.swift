// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import CoreGraphics

struct AppSettings: Equatable {
    var accentColorPreference: AccentColorPreference
    var debounceDelay: Double
    var isAdvancedDebugEnabled: Bool
    var advancedDebugActivationDate: Date?
    var isBasicDebugEnabled: Bool
    var displayLanguage: Language
    var overlayOpacity: Double
    var previousProfileShortcut: KeyboardShortcut?
    var nextProfileShortcut: KeyboardShortcut?
    var tileOverlayOpacity: Double
    var utilityKey: UtilityKey
    var deactivationKey: UtilityKey?
    var settingsViewHeight: Double?
    var settingsViewPosition: SettingsWindowPosition?
    var suppressOnboarding: Bool
    // Global UI preference to disable animations across the app's custom effects
    var animationsDisabled: Bool

    init(
        accentColorPreference: AccentColorPreference = DefaultConfiguration.accentColorPreference,
        debounceDelay: Double = DefaultConfiguration.debounceDelay,
        isAdvancedDebugEnabled: Bool = DefaultConfiguration.debugMode,
    advancedDebugActivationDate: Date? = nil,
        isBasicDebugEnabled: Bool = DefaultConfiguration.basicDebugMode,
        displayLanguage: Language = DefaultConfiguration.language,
        overlayOpacity: Double = DefaultConfiguration.overlayOpacity,
    previousProfileShortcut: KeyboardShortcut? = DefaultConfiguration.previousProfileShortcut,
    nextProfileShortcut: KeyboardShortcut? = DefaultConfiguration.nextProfileShortcut,
        tileOverlayOpacity: Double = DefaultConfiguration.tileOverlayOpacity,
        utilityKey: UtilityKey = DefaultConfiguration.utilityKey,
        deactivationKey: UtilityKey? = DefaultConfiguration.deactivationKey,
        settingsViewHeight: Double? = nil,
        settingsViewPosition: SettingsWindowPosition? = nil,
        suppressOnboarding: Bool = DefaultConfiguration.suppressOnboarding,
        animationsDisabled: Bool = DefaultConfiguration.animationsDisabled
    ) {
        self.accentColorPreference = accentColorPreference
        self.debounceDelay = debounceDelay
        self.isAdvancedDebugEnabled = isAdvancedDebugEnabled
    self.advancedDebugActivationDate = advancedDebugActivationDate
        self.isBasicDebugEnabled = isBasicDebugEnabled
        self.displayLanguage = displayLanguage
        self.overlayOpacity = overlayOpacity
    self.previousProfileShortcut = previousProfileShortcut
    self.nextProfileShortcut = nextProfileShortcut
        self.tileOverlayOpacity = tileOverlayOpacity
        self.utilityKey = utilityKey
        self.deactivationKey = deactivationKey
        self.settingsViewHeight = settingsViewHeight
        self.settingsViewPosition = settingsViewPosition
        self.suppressOnboarding = suppressOnboarding
        self.animationsDisabled = animationsDisabled
    }

    static func defaults() -> AppSettings { AppSettings() }
}

struct SettingsWindowPosition: Codable, Equatable {
    var x: Double
    var y: Double

    init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    init(point: CGPoint) {
        self.init(x: point.x, y: point.y)
    }

    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}
