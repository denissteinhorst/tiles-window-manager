// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import SwiftUI
import ApplicationServices

final class GlobalStore: ObservableObject {
	@Published private(set) var global: Global
	@Published private(set) var settings: AppSettings
	@Published var showError = false
	@Published var suppressOnboarding: Bool
    // Global UI preference to disable custom animations
    @Published var animationsDisabled: Bool

	static let shared = GlobalStore()

	private let database = DatabaseService.shared
	private let debugStore: DebugStore
	private let colorStore = ColorStore.shared
	private var cursorMonitoringTimer: Timer?
	private var activeProfileOverrideContext: Profile?

	private init() {
		self.debugStore = DebugStore.shared
		let hasAccessibilityPermission = AXIsProcessTrusted()

		do {
			let loadedSettings = try database.loadSettings()
			let (sanitizedSettings, needsPersist, advancedDisabled) = GlobalStore.sanitizeAdvancedDebugState(for: loadedSettings)
			if needsPersist {
				try? database.persist(settings: sanitizedSettings)
				if advancedDisabled {
					debugStore.clearAllMessages()
				}
			}
			self.settings = sanitizedSettings
			self.suppressOnboarding = sanitizedSettings.suppressOnboarding
			self.animationsDisabled = sanitizedSettings.animationsDisabled
			self.global = Global(
				isAdvancedDebugEnabled: sanitizedSettings.isAdvancedDebugEnabled,
				isBasicDebugEnabled: sanitizedSettings.isBasicDebugEnabled,
				currentMonitorName: "",
				currentActiveProfile: "",
				activeWindowPid: "",
				activeWindowTitle: "",
				isMouseDown: false,
				isDragging: false,
				utilityKey: sanitizedSettings.utilityKey,
				deactivationKey: sanitizedSettings.deactivationKey,
				isUtilityKeyPressed: UtilityKeyBehavior.defaultPressedState(for: sanitizedSettings.utilityKey, isDeactivationPressed: false),
				isDeactivationKeyPressed: false,
				hasAccessibilityPerm: hasAccessibilityPermission,
				debounceDelay: sanitizedSettings.debounceDelay,
				previousProfileShortcut: sanitizedSettings.previousProfileShortcut,
				nextProfileShortcut: sanitizedSettings.nextProfileShortcut,
				language: sanitizedSettings.displayLanguage
			)
		} catch {
			let defaults = AppSettings.defaults()
			self.settings = defaults
			self.suppressOnboarding = defaults.suppressOnboarding
			self.animationsDisabled = defaults.animationsDisabled
			self.global = Global(
				isAdvancedDebugEnabled: defaults.isAdvancedDebugEnabled,
				isBasicDebugEnabled: defaults.isBasicDebugEnabled,
				currentMonitorName: "",
				currentActiveProfile: "",
				activeWindowPid: "",
				activeWindowTitle: "",
				isMouseDown: false,
				isDragging: false,
				utilityKey: defaults.utilityKey,
				deactivationKey: defaults.deactivationKey,
				isUtilityKeyPressed: UtilityKeyBehavior.defaultPressedState(for: defaults.utilityKey, isDeactivationPressed: false),
				isDeactivationKeyPressed: false,
				hasAccessibilityPerm: hasAccessibilityPermission,
				debounceDelay: defaults.debounceDelay,
				previousProfileShortcut: defaults.previousProfileShortcut,
				nextProfileShortcut: defaults.nextProfileShortcut,
				language: defaults.displayLanguage
			)
			showError = true
		}

		applyActiveProfileOverrides(nil)

		database.registerDebugRecordingPredicate { [weak self] in
			self?.debugStore.isDebugEnabled ?? false
		}
		debugStore.isDebugEnabled = global.isAdvancedDebugEnabled

		NotificationCenter.default.addObserver(
			self,
			selector: #selector(handleDatabaseSettingsChange),
			name: .databaseSettingsDidChange,
			object: nil
		)
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(handleDatabaseReset),
			name: .databaseDidReset,
			object: nil
		)
	}

	deinit {
		NotificationCenter.default.removeObserver(self)
	}

	// MARK: - Persistent Settings Updates

	private static func sanitizeAdvancedDebugState(for settings: AppSettings) -> (AppSettings, Bool, Bool) {
		var sanitized = settings
		var needsPersist = false
		var advancedDisabled = false

		if sanitized.isAdvancedDebugEnabled {
			guard let activationDate = sanitized.advancedDebugActivationDate else {
				sanitized.isAdvancedDebugEnabled = false
				sanitized.advancedDebugActivationDate = nil
				needsPersist = true
				advancedDisabled = true
				return (sanitized, needsPersist, advancedDisabled)
			}
			if !Calendar.current.isDateInToday(activationDate) {
				sanitized.isAdvancedDebugEnabled = false
				sanitized.advancedDebugActivationDate = nil
				needsPersist = true
				advancedDisabled = true
			}
		} else if sanitized.advancedDebugActivationDate != nil {
			sanitized.advancedDebugActivationDate = nil
			needsPersist = true
		}

		return (sanitized, needsPersist, advancedDisabled)
	}

	var debounceDelay: Double {
		get { settings.debounceDelay }
		set {
			let bounded = min(max(newValue, 0.0), 1.0)
			guard settings.debounceDelay != bounded else { return }
			updateSettings({ $0.debounceDelay = bounded })
			debugStore.addMessage(
				source: "GlobalStore",
				message: "Debounce delay updated to: \(String(format: "%.2f", bounded)) seconds",
				group: "Settings"
			)
			NotificationCenter.default.post(name: NSNotification.Name("DebounceTimeChanged"), object: nil)
		}
	}

	func updateDebugState(_ isAdvanced: Bool) {
		guard settings.isAdvancedDebugEnabled != isAdvanced else { return }
		updateSettings({ stored in
			stored.isAdvancedDebugEnabled = isAdvanced
			stored.advancedDebugActivationDate = isAdvanced ? Date() : nil
		})
		debugStore.isDebugEnabled = isAdvanced

		if isAdvanced {
			debugStore.addMessage(
				source: "GlobalStore",
				message: "Debug mode enabled",
				group: "Informal"
			)
		} else {
			debugStore.clearAllMessages()
			database.purgeDebugMessages()
		}
	}

	func updateBasicDebugEnabled(_ enabled: Bool) {
		guard settings.isBasicDebugEnabled != enabled else { return }
		updateSettings({ stored in
			stored.isBasicDebugEnabled = enabled
			if !enabled {
				stored.isAdvancedDebugEnabled = false
				stored.advancedDebugActivationDate = nil
			}
		})

		if !enabled {
			debugStore.isDebugEnabled = false
			debugStore.clearAllMessages()
			database.purgeDebugMessages()
		} else {
			debugStore.addMessage(
				source: "GlobalStore",
				message: "Basic debugging mode enabled",
				group: "Informal"
			)
		}
	}

	func updateUtilityKey(_ key: UtilityKey) {
		guard settings.utilityKey != key else { return }
		updateSettings { $0.utilityKey = key }
		// Also update global.utilityKey to keep them in sync
		global.utilityKey = key
		// If no active profile override, also update effectiveUtilityKey
		if activeProfileOverrideContext?.utilityKeyOverride == nil {
			applyEffectiveUtilityKey(key)
		}
		debugStore.addMessage(
			source: "GlobalStore",
			message: "Utility key updated to: \(key.displayName)",
			group: "Informal"
		)
	}

	func updateDeactivationKey(_ key: UtilityKey?) {
		guard settings.deactivationKey != key else { return }
		updateSettings { $0.deactivationKey = key }
		let message: String
		if let key {
			message = "Deactivation key updated to: \(key.displayName)"
		} else {
			message = "Deactivation key cleared"
		}
		debugStore.addMessage(
			source: "GlobalStore",
			message: message,
			group: "Informal"
		)
	}

	func updatePreviousProfileShortcut(_ shortcut: KeyboardShortcut?) {
		guard settings.previousProfileShortcut != shortcut else { return }
		updateSettings { $0.previousProfileShortcut = shortcut }
		if let shortcut {
			debugStore.addMessage(
				source: "GlobalStore",
				message: "Previous profile shortcut set to: \(shortcut.displayString)",
				group: "Settings"
			)
		} else {
			debugStore.addMessage(
				source: "GlobalStore",
				message: "Previous profile shortcut cleared",
				group: "Settings"
			)
		}
	}

	func updateNextProfileShortcut(_ shortcut: KeyboardShortcut?) {
		guard settings.nextProfileShortcut != shortcut else { return }
		updateSettings { $0.nextProfileShortcut = shortcut }
		if let shortcut {
			debugStore.addMessage(
				source: "GlobalStore",
				message: "Next profile shortcut set to: \(shortcut.displayString)",
				group: "Settings"
			)
		} else {
			debugStore.addMessage(
				source: "GlobalStore",
				message: "Next profile shortcut cleared",
				group: "Settings"
			)
		}
	}

	func updateLanguage(_ language: Language) {
		guard settings.displayLanguage != language else { return }
		updateSettings { $0.displayLanguage = language }
		// Update localization service
		LocalizationService.shared.setLanguage(language)
		// Update global state
		global.language = language
		debugStore.addMessage(
			source: "GlobalStore",
			message: "Language updated to: \(language.displayName)",
			group: "Settings"
		)
	}

	func resetSettingsToDefaults() {
		let defaults = AppSettings.defaults()
		updateSettings(andPersist: defaults)
		suppressOnboarding = defaults.suppressOnboarding
		debugStore.addMessage(
			source: "GlobalStore",
			message: "Settings reset to defaults",
			group: "Settings"
		)
	}

	func updateAccentColorPreference(_ preference: AccentColorPreference) {
		guard settings.accentColorPreference != preference else { return }
		updateSettings { $0.accentColorPreference = preference }
		debugStore.addMessage(
			source: "GlobalStore",
			message: "Accent color preference updated to: \(preference.rawValue)",
			group: "Settings"
		)
	}

	func updateSuppressOnboarding(_ suppress: Bool) {
		guard settings.suppressOnboarding != suppress else { return }
		updateSettings { $0.suppressOnboarding = suppress }
		suppressOnboarding = suppress
	}

	func updateSettingsViewHeight(_ height: Double) {
		let minHeight = Double(SettingsWindowMetrics.minHeight)
		let maxHeight = Double(SettingsWindowMetrics.maxHeight)
		let clamped = min(max(height, minHeight), maxHeight)
		guard settings.settingsViewHeight != clamped else { return }
		updateSettingsWithoutPropagation { $0.settingsViewHeight = clamped }
	}

	func updateSettingsViewPosition(_ position: SettingsWindowPosition) {
		guard settings.settingsViewPosition != position else { return }
		updateSettingsWithoutPropagation { $0.settingsViewPosition = position }
	}

	// MARK: - Volatile State Updates

	func updateCurrentMonitor() {
		if let currentMonitor = getCurrentMonitor() {
			updateGlobal { state in
				state.currentMonitorName = currentMonitor.device
			}
		}
	}

	func updateActiveWindowData(_ reference: String?, pid: pid_t? = nil) {
		updateGlobal { global in
			global.activeWindowTitle = reference
			global.activeWindowPid = pid.map { String($0) }
		}
	}

	func updateDraggingState(_ isDragging: Bool) {
		guard global.isDragging != isDragging else { return }
		updateGlobal { $0.isDragging = isDragging }
		debugStore.addMessage(
			source: "GlobalStore",
			message: "Dragging state updated to: \(isDragging ? "TRUE" : "FALSE")",
			group: "Debug"
		)
	}

	func updateUtilityKeyPressed(_ isPressed: Bool) {
		updateGlobal { state in
			let target = UtilityKeyBehavior.desiredPressedState(
				for: state.effectiveUtilityKey,
				physicalPress: isPressed,
				isDeactivationPressed: state.isDeactivationKeyPressed
			)
			if state.isUtilityKeyPressed != target {
				state.isUtilityKeyPressed = target
			}
		}
	}

	func updateDeactivationKeyPressed(_ isPressed: Bool) {
		updateGlobal { state in
			guard state.isDeactivationKeyPressed != isPressed else { return }
			state.isDeactivationKeyPressed = isPressed
			let target = UtilityKeyBehavior.desiredPressedState(
				for: state.effectiveUtilityKey,
				physicalPress: state.isUtilityKeyPressed,
				isDeactivationPressed: isPressed
			)
			if state.isUtilityKeyPressed != target {
				state.isUtilityKeyPressed = target
			}
		}
	}

	func updateAccessibilityPermission(_ hasPermission: Bool) {
		guard global.hasAccessibilityPerm != hasPermission else { return }
		updateGlobal { $0.hasAccessibilityPerm = hasPermission }
	}

	func updateMouseDownState(_ isMouseDown: Bool) {
		updateGlobal { $0.isMouseDown = isMouseDown }
	}

	func updateDebounceDelay(_ seconds: Double) {
		debounceDelay = seconds
	}

	func updateActiveProfile(_ profileId: String?) {
		DispatchQueue.main.async { [weak self] in
			self?.updateGlobal { $0.currentActiveProfile = profileId }
			self?.debugStore.addMessage(
				source: "GlobalStore",
				message: "Active profile updated to: \(profileId ?? "none")",
				group: "Informal"
			)
		}
	}

	func applyActiveProfileOverrides(_ profile: Profile?) {
		activeProfileOverrideContext = profile
		let effectiveUtilityKey = profile?.utilityKeyOverride ?? settings.utilityKey
		global.deactivationKey = settings.deactivationKey
		global.isDeactivationKeyPressed = false
		applyEffectiveUtilityKey(effectiveUtilityKey)
		let accentPreference = profile?.accentColorOverride ?? settings.accentColorPreference
		colorStore.updateAccentColor(for: accentPreference)
	}

	// MARK: - Monitoring

	func startMonitoringCursorPosition() {
		cursorMonitoringTimer?.invalidate()
		cursorMonitoringTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
			self?.updateCurrentMonitor()
		}
	}

	func stopMonitoringCursorPosition() {
		cursorMonitoringTimer?.invalidate()
		cursorMonitoringTimer = nil
	}

	// MARK: - Helpers

	private func updateSettings(_ mutation: (inout AppSettings) -> Void) {
		var updated = settings
		mutation(&updated)
		updateSettings(andPersist: updated)
	}

	private func updateSettingsWithoutPropagation(_ mutation: (inout AppSettings) -> Void) {
		var updated = settings
		mutation(&updated)
		guard updated != settings else { return }
		settings = updated
		do {
			try database.persist(settings: updated)
		} catch {
			showError = true
		}
	}

	private func updateSettings(andPersist updated: AppSettings) {
		guard updated != settings else { return }
		settings = updated
		suppressOnboarding = updated.suppressOnboarding
		applySettingsToGlobal(updated)
		debugStore.isDebugEnabled = updated.isAdvancedDebugEnabled
		applyActiveProfileOverrides(activeProfileOverrideContext)

		do {
			try database.persist(settings: updated)
		} catch {
			showError = true
		}
	}

	private func applySettingsToGlobal(_ settings: AppSettings) {
		global.debounceDelay = settings.debounceDelay
		if global.deactivationKey != settings.deactivationKey {
			global.deactivationKey = settings.deactivationKey
			global.isDeactivationKeyPressed = false
		}
		applyEffectiveUtilityKey(settings.utilityKey)
		global.isAdvancedDebugEnabled = settings.isAdvancedDebugEnabled
		global.isBasicDebugEnabled = settings.isBasicDebugEnabled
		global.language = settings.displayLanguage
		global.previousProfileShortcut = settings.previousProfileShortcut
		global.nextProfileShortcut = settings.nextProfileShortcut
		NotificationCenter.default.post(name: NSNotification.Name("DebounceTimeChanged"), object: nil)
	}

	private func applyEffectiveUtilityKey(_ key: UtilityKey) {
		let updateBlock = { [weak self] in
			guard let self else { return }
			let previousKey = self.global.effectiveUtilityKey
			if previousKey != key {
				self.global.effectiveUtilityKey = key
				self.global.isDeactivationKeyPressed = false
				let desired = UtilityKeyBehavior.defaultPressedState(for: key, isDeactivationPressed: false)
				if self.global.isUtilityKeyPressed != desired {
					self.global.isUtilityKeyPressed = desired
				}
			} else if UtilityKeyBehavior.mode(for: key) == .alwaysActive {
				let desired = UtilityKeyBehavior.defaultPressedState(for: key, isDeactivationPressed: self.global.isDeactivationKeyPressed)
				if self.global.isUtilityKeyPressed != desired {
					self.global.isUtilityKeyPressed = desired
				}
			}
		}
		if Thread.isMainThread {
			updateBlock()
		} else {
			DispatchQueue.main.async(execute: updateBlock)
		}
	}

	private func updateGlobal(_ updater: @escaping (inout Global) -> Void) {
		let apply = { [weak self] in
			guard let self else { return }
			var snapshot = self.global
			updater(&snapshot)
			self.global = snapshot
		}
		if Thread.isMainThread {
			apply()
		} else {
			DispatchQueue.main.async(execute: apply)
		}
	}

	@objc private func handleDatabaseSettingsChange() {
		reloadSettingsFromDatabase()
	}

	@objc private func handleDatabaseReset() {
		reloadSettingsFromDatabase()
	}

	private func reloadSettingsFromDatabase() {
		var loaded: AppSettings?
		do {
			loaded = try database.loadSettings()
		} catch {
			showError = true
		}

		guard let loaded else { return }
		let (sanitized, needsPersist, advancedDisabled) = GlobalStore.sanitizeAdvancedDebugState(for: loaded)
		if needsPersist {
			try? database.persist(settings: sanitized)
		}
		DispatchQueue.main.async {
			self.settings = sanitized
			self.suppressOnboarding = sanitized.suppressOnboarding
			self.animationsDisabled = sanitized.animationsDisabled
			self.applySettingsToGlobal(sanitized)
			self.debugStore.isDebugEnabled = sanitized.isAdvancedDebugEnabled
			if advancedDisabled {
				self.debugStore.clearAllMessages()
			}
			let activeProfile = ProfileStore.shared.getActiveProfile()
			self.applyActiveProfileOverrides(activeProfile)
		}
	}

    // MARK: - UI Preferences
    func updateAnimationsDisabled(_ disabled: Bool) {
        guard settings.animationsDisabled != disabled else { return }
        updateSettings { $0.animationsDisabled = disabled }
        animationsDisabled = disabled
    }
}
