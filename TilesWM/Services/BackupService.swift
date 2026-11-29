// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import UniformTypeIdentifiers

class BackupService {
    static let shared = BackupService()
    private let debugStore: DebugStore
    private let globalStore = GlobalStore.shared
    private let database = DatabaseService.shared

    private init() {
        self.debugStore = DebugStore.shared
    }

    // Unified single schema (version 1) – alphabetically sorted keys by encoder
    struct BackupPayload: Codable {
        struct BackupProfile: Codable {
            var id: UUID
            var isActive: Bool
            var monitors: [Monitor]
            var name: String
            var order: Int
            var overlayOpacity: Double?
            var tileOverlayOpacity: Double?
            var utilityKeyOverride: UtilityKey?
            var accentColorOverride: AccentColorPreference?
        }
        struct Settings: Codable {
            var accentColorPreference: AccentColorPreference?
            var advancedDebugActivationDate: Date?
            var debounceDelay: Double
            var isAdvancedDebugEnabled: Bool
            var isBasicDebugEnabled: Bool?
            var language: Language?
            var overlayOpacity: Double?
            var previousProfileShortcut: KeyboardShortcut?
            var nextProfileShortcut: KeyboardShortcut?
            var settingsViewHeight: Double?
            var settingsViewPosition: SettingsWindowPosition?
            var suppressOnboarding: Bool
            var tileOverlayOpacity: Double?
            var utilityKey: UtilityKey
            var deactivationKey: UtilityKey?
            var animationsDisabled: Bool

            enum CodingKeys: String, CodingKey {
                case accentColorPreference
                case advancedDebugActivationDate
                case debounceDelay
                case isAdvancedDebugEnabled
                case isBasicDebugEnabled
                case language
                case overlayOpacity
                case previousProfileShortcut
                case nextProfileShortcut
                case settingsViewHeight
                case settingsViewPosition
                case suppressOnboarding
                case tileOverlayOpacity
                case utilityKey
                case deactivationKey
                case animationsDisabled
                // legacy key still recognized on decode for advanced debug
                case isDebug
            }

            init(accentColorPreference: AccentColorPreference?,
                 advancedDebugActivationDate: Date?,
                 debounceDelay: Double,
                 isAdvancedDebugEnabled: Bool,
                 isBasicDebugEnabled: Bool?,
                 language: Language?,
                 overlayOpacity: Double?,
                 previousProfileShortcut: KeyboardShortcut?,
                 nextProfileShortcut: KeyboardShortcut?,
                 settingsViewHeight: Double?,
                 settingsViewPosition: SettingsWindowPosition?,
                 suppressOnboarding: Bool,
                 tileOverlayOpacity: Double?,
                 utilityKey: UtilityKey,
                 deactivationKey: UtilityKey?,
                 animationsDisabled: Bool) {
                self.accentColorPreference = accentColorPreference
                self.advancedDebugActivationDate = advancedDebugActivationDate
                self.debounceDelay = debounceDelay
                self.isAdvancedDebugEnabled = isAdvancedDebugEnabled
                self.isBasicDebugEnabled = isBasicDebugEnabled
                self.language = language
                self.overlayOpacity = overlayOpacity
                self.previousProfileShortcut = previousProfileShortcut
                self.nextProfileShortcut = nextProfileShortcut
                self.settingsViewHeight = settingsViewHeight
                self.settingsViewPosition = settingsViewPosition
                self.suppressOnboarding = suppressOnboarding
                self.tileOverlayOpacity = tileOverlayOpacity
                self.utilityKey = utilityKey
                self.deactivationKey = deactivationKey
                self.animationsDisabled = animationsDisabled
            }

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                accentColorPreference = try c.decodeIfPresent(AccentColorPreference.self, forKey: .accentColorPreference)
                advancedDebugActivationDate = try c.decodeIfPresent(Date.self, forKey: .advancedDebugActivationDate)
                debounceDelay = try c.decode(Double.self, forKey: .debounceDelay)
                if let adv = try c.decodeIfPresent(Bool.self, forKey: .isAdvancedDebugEnabled) {
                    isAdvancedDebugEnabled = adv
                } else {
                    isAdvancedDebugEnabled = try c.decodeIfPresent(Bool.self, forKey: .isDebug) ?? false
                }
                isBasicDebugEnabled = try c.decodeIfPresent(Bool.self, forKey: .isBasicDebugEnabled)
                language = try c.decodeIfPresent(Language.self, forKey: .language)
                overlayOpacity = try c.decodeIfPresent(Double.self, forKey: .overlayOpacity)
                previousProfileShortcut = try c.decodeIfPresent(KeyboardShortcut.self, forKey: .previousProfileShortcut)
                nextProfileShortcut = try c.decodeIfPresent(KeyboardShortcut.self, forKey: .nextProfileShortcut)
                settingsViewHeight = try c.decodeIfPresent(Double.self, forKey: .settingsViewHeight)
                settingsViewPosition = try c.decodeIfPresent(SettingsWindowPosition.self, forKey: .settingsViewPosition)
                suppressOnboarding = try c.decodeIfPresent(Bool.self, forKey: .suppressOnboarding) ?? DefaultConfiguration.suppressOnboarding
                tileOverlayOpacity = try c.decodeIfPresent(Double.self, forKey: .tileOverlayOpacity)
                utilityKey = try c.decode(UtilityKey.self, forKey: .utilityKey)
                deactivationKey = try c.decodeIfPresent(UtilityKey.self, forKey: .deactivationKey)
                animationsDisabled = try c.decodeIfPresent(Bool.self, forKey: .animationsDisabled) ?? DefaultConfiguration.animationsDisabled
            }

            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encodeIfPresent(accentColorPreference, forKey: .accentColorPreference)
                try c.encodeIfPresent(advancedDebugActivationDate, forKey: .advancedDebugActivationDate)
                try c.encode(debounceDelay, forKey: .debounceDelay)
                try c.encode(isAdvancedDebugEnabled, forKey: .isAdvancedDebugEnabled)
                try c.encodeIfPresent(isBasicDebugEnabled, forKey: .isBasicDebugEnabled)
                try c.encodeIfPresent(language, forKey: .language)
                try c.encodeIfPresent(overlayOpacity, forKey: .overlayOpacity)
                try c.encodeIfPresent(previousProfileShortcut, forKey: .previousProfileShortcut)
                try c.encodeIfPresent(nextProfileShortcut, forKey: .nextProfileShortcut)
                try c.encodeIfPresent(settingsViewHeight, forKey: .settingsViewHeight)
                try c.encodeIfPresent(settingsViewPosition, forKey: .settingsViewPosition)
                try c.encode(suppressOnboarding, forKey: .suppressOnboarding)
                try c.encodeIfPresent(tileOverlayOpacity, forKey: .tileOverlayOpacity)
                try c.encode(utilityKey, forKey: .utilityKey)
                try c.encodeIfPresent(deactivationKey, forKey: .deactivationKey)
                try c.encode(animationsDisabled, forKey: .animationsDisabled)
                // Intentionally do not encode legacy isDebug key
            }
        }
        var createdAt: Date
        var profiles: [BackupProfile]
        var settings: Settings
        var version: Int
    }

    func backup(profiles: [Profile], completion: @escaping (Bool, String) -> Void) {
        let exportProfiles: [Profile]
        if let databaseProfiles = try? database.fetchProfiles(), !databaseProfiles.isEmpty {
            exportProfiles = databaseProfiles
        } else {
            exportProfiles = profiles
        }
        let payload = makeUnifiedPayload(profiles: exportProfiles)
        guard let jsonData = try? encoder().encode(payload),
              let rawJSONString = String(data: jsonData, encoding: .utf8) else {
            completion(false, "Backup Failed! Could not encode backup payload")
            self.debugStore.addMessage(
                source: "BackupService",
                message: "Backup Failed! Could not encode backup payload",
                group: "Error"
            )
            return
        }

        // Normalize colon spacing to be right after the key (e.g., "key": value)
        let jsonString = formatJSONString(rawJSONString)

        showSaveFileDialog(
            defaultFilename: generateBackupFilename(),
            allowedTypes: [.json]
        ) { url in
            guard let url = url else { return }
            do {
                try jsonString.write(to: url, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([
                    .posixPermissions: NSNumber(value: 0o444)
                ], ofItemAtPath: url.path)
                completion(true, LocalizationService.shared.string("backup.export_message"))
                self.debugStore.addMessage(
                    source: "BackupService",
                    message: "Profile data has been backed up successfully",
                    group: "Informal"
                )
            } catch {
                completion(false, error.localizedDescription)
            }
        }
    }

    func restore(completion: @escaping (Result<[Profile], Error>) -> Void) {
        showOpenFileDialog(
            title: LocalizationService.shared.string("backup.select_backup_file"),
            message: LocalizationService.shared.string("backup.choose_backup_file"),
            allowedTypes: [UTType(filenameExtension: "json")!]
        ) { url in
            guard let url = url else { return }

            do {
                let data = try Data(contentsOf: url)
                let decoder = JSONDecoder()
                // Try new payload first
                if let unified = try? decoder.decode(BackupPayload.self, from: data) {
                    let appSettings = self.appSettings(from: unified.settings)
                    let reconstructed = unified.profiles.map { bp in
                        Profile(
                            id: bp.id,
                            name: bp.name,
                            monitors: bp.monitors,
                            isActive: bp.isActive,
                            order: bp.order,
                            overlayOpacity: bp.overlayOpacity ?? appSettings.overlayOpacity,
                            tileOverlayOpacity: bp.tileOverlayOpacity ?? appSettings.tileOverlayOpacity,
                            utilityKeyOverride: bp.utilityKeyOverride,
                            accentColorOverride: bp.accentColorOverride
                        )
                    }
                    try self.database.replaceDatabase(settings: appSettings, profiles: reconstructed)
                    ColorStore.shared.updateAccentColor(for: appSettings.accentColorPreference)
                    completion(.success(reconstructed))
                    self.debugStore.addMessage(
                        source: "BackupService",
                        message: "Backup (v1) restored",
                        group: "Informal"
                    )
                } else {
                    // Fallback to legacy array-of-profiles format
                    let profiles = try decoder.decode([Profile].self, from: data)
                    let settings = AppSettings.defaults()
                    try self.database.replaceDatabase(settings: settings, profiles: profiles)
                    ColorStore.shared.updateAccentColor(for: settings.accentColorPreference)
                    completion(.success(profiles))
                    self.debugStore.addMessage(
                        source: "BackupService",
                        message: "Legacy profile-only backup restored",
                        group: "Informal"
                    )
                }
            } catch {
                completion(.failure(error))
                self.debugStore.addMessage(
                    source: "BackupService",
                    message: "Restore Failed: \(error.localizedDescription)",
                    group: "Informal"
                )
            }
        }
    }

    private func generateBackupFilename() -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd-HH-mm-ss"
        return "tileswm-backup-\(dateFormatter.string(from: Date())).json"
    }

    // Unified builder
    func makeUnifiedPayload(profiles: [Profile]) -> BackupPayload {
        let settings = globalStore.settings
        let accent = settings.accentColorPreference
        let overlay = settings.overlayOpacity
        let tileOverlay = settings.tileOverlayOpacity
        let compactProfiles: [BackupPayload.BackupProfile] = profiles.map { p in
            .init(
                id: p.id,
                isActive: p.isActive,
                monitors: p.monitors,
                name: p.name,
                order: p.order,
                overlayOpacity: p.overlayOpacity,
                tileOverlayOpacity: p.tileOverlayOpacity,
                utilityKeyOverride: p.utilityKeyOverride,
                accentColorOverride: p.accentColorOverride
            )
        }
        let payloadSettings = BackupPayload.Settings(
            accentColorPreference: accent,
            advancedDebugActivationDate: settings.advancedDebugActivationDate,
            debounceDelay: settings.debounceDelay,
            isAdvancedDebugEnabled: settings.isAdvancedDebugEnabled,
            isBasicDebugEnabled: settings.isBasicDebugEnabled,
            language: settings.displayLanguage,
            overlayOpacity: overlay,
            previousProfileShortcut: settings.previousProfileShortcut,
            nextProfileShortcut: settings.nextProfileShortcut,
            settingsViewHeight: settings.settingsViewHeight,
            settingsViewPosition: settings.settingsViewPosition,
            suppressOnboarding: settings.suppressOnboarding,
            tileOverlayOpacity: tileOverlay,
            utilityKey: settings.utilityKey,
            deactivationKey: settings.deactivationKey,
            animationsDisabled: settings.animationsDisabled
        )
        return BackupPayload(
            createdAt: Date(),
            profiles: compactProfiles,
            settings: payloadSettings,
            version: 1
        )
    }

    func latestPayloadFromDatabase() -> BackupPayload? {
        guard let profiles = try? database.fetchProfiles() else { return nil }
        return makeUnifiedPayload(profiles: profiles)
    }

    func encoder() -> JSONEncoder {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return enc
    }

    /// Ensures JSON uses "key": value formatting by removing any spaces before the colon.
    /// Foundation's JSONEncoder(.prettyPrinted) emits "key" : value; this normalizes it.
    func formatJSONString(_ string: String) -> String {
        // Replace any whitespace between a closing quote and a colon
        // pattern: "\s+: -> ":
        if let regex = try? NSRegularExpression(pattern: #""\s+:"#) {
            let range = NSRange(string.startIndex..., in: string)
            return regex.stringByReplacingMatches(in: string, options: [], range: range, withTemplate: "\":")
        }
        // Fallback simple replacement for the common case
        return string.replacingOccurrences(of: "\" :", with: "\":")
    }

    private func appSettings(from settings: BackupPayload.Settings) -> AppSettings {
        AppSettings(
            accentColorPreference: settings.accentColorPreference ?? DefaultConfiguration.accentColorPreference,
            debounceDelay: settings.debounceDelay,
            isAdvancedDebugEnabled: settings.isAdvancedDebugEnabled,
            advancedDebugActivationDate: settings.advancedDebugActivationDate,
            isBasicDebugEnabled: settings.isBasicDebugEnabled ?? DefaultConfiguration.basicDebugMode,
            displayLanguage: settings.language ?? DefaultConfiguration.language,
            overlayOpacity: settings.overlayOpacity ?? DefaultConfiguration.overlayOpacity,
            previousProfileShortcut: settings.previousProfileShortcut,
            nextProfileShortcut: settings.nextProfileShortcut,
            tileOverlayOpacity: settings.tileOverlayOpacity ?? DefaultConfiguration.tileOverlayOpacity,
            utilityKey: settings.utilityKey,
            deactivationKey: settings.deactivationKey,
            settingsViewHeight: settings.settingsViewHeight,
            settingsViewPosition: settings.settingsViewPosition,
            suppressOnboarding: settings.suppressOnboarding,
            animationsDisabled: settings.animationsDisabled
        )
    }
}
