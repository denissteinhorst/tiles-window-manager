import Foundation
import UniformTypeIdentifiers

class BackupService {
    static let shared = BackupService()
    private let debugStore: DebugStore
    private let globalStore = GlobalStore.shared

    private init() {
        self.debugStore = DebugStore.shared
    }

    // MARK: - Payload Versions
    // V1 (legacy/current before removal of per-profile accentColorPreference duplication)
    struct BackupPayload: Codable {
        struct Settings: Codable {
            var utilityKey: UtilityKey
            var debounceDelay: Double
            var profileManagerShortcut: ProfileManagerShortcut?
            var language: Language?
            var isAdvancedDebugEnabled: Bool
            var isBasicDebugEnabled: Bool?
            var accentColorPreference: AccentColorPreference?
            var overlayOpacity: Double?
            var tileOverlayOpacity: Double?
            // Backward compatibility for legacy key
            enum CodingKeys: String, CodingKey { case utilityKey, debounceDelay, profileManagerShortcut, language, isAdvancedDebugEnabled, isBasicDebugEnabled, accentColorPreference, overlayOpacity, tileOverlayOpacity, isDebug }
            init(utilityKey: UtilityKey, debounceDelay: Double, profileManagerShortcut: ProfileManagerShortcut?, language: Language?, isAdvancedDebugEnabled: Bool, isBasicDebugEnabled: Bool?, accentColorPreference: AccentColorPreference?, overlayOpacity: Double? = nil, tileOverlayOpacity: Double? = nil) {
                self.utilityKey = utilityKey
                self.debounceDelay = debounceDelay
                self.profileManagerShortcut = profileManagerShortcut
                self.language = language
                self.isAdvancedDebugEnabled = isAdvancedDebugEnabled
                self.isBasicDebugEnabled = isBasicDebugEnabled
                self.accentColorPreference = accentColorPreference
                self.overlayOpacity = overlayOpacity
                self.tileOverlayOpacity = tileOverlayOpacity
            }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                self.utilityKey = try c.decode(UtilityKey.self, forKey: .utilityKey)
                self.debounceDelay = try c.decode(Double.self, forKey: .debounceDelay)
                self.profileManagerShortcut = try c.decodeIfPresent(ProfileManagerShortcut.self, forKey: .profileManagerShortcut)
                self.language = try c.decodeIfPresent(Language.self, forKey: .language)
                if let adv = try c.decodeIfPresent(Bool.self, forKey: .isAdvancedDebugEnabled) {
                    self.isAdvancedDebugEnabled = adv
                } else {
                    self.isAdvancedDebugEnabled = try c.decodeIfPresent(Bool.self, forKey: .isDebug) ?? false
                }
                self.isBasicDebugEnabled = try c.decodeIfPresent(Bool.self, forKey: .isBasicDebugEnabled)
                self.accentColorPreference = try c.decodeIfPresent(AccentColorPreference.self, forKey: .accentColorPreference)
                self.overlayOpacity = try c.decodeIfPresent(Double.self, forKey: .overlayOpacity)
                self.tileOverlayOpacity = try c.decodeIfPresent(Double.self, forKey: .tileOverlayOpacity)
            }
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(utilityKey, forKey: .utilityKey)
                try c.encode(debounceDelay, forKey: .debounceDelay)
                try c.encode(profileManagerShortcut, forKey: .profileManagerShortcut)
                try c.encode(language, forKey: .language)
                try c.encode(isAdvancedDebugEnabled, forKey: .isAdvancedDebugEnabled)
                try c.encode(isBasicDebugEnabled, forKey: .isBasicDebugEnabled)
                try c.encode(accentColorPreference, forKey: .accentColorPreference)
                try c.encode(overlayOpacity, forKey: .overlayOpacity)
                try c.encode(tileOverlayOpacity, forKey: .tileOverlayOpacity)
            }
        }
        var version: Int
        var createdAt: Date
        var profiles: [Profile]
        var settings: Settings
    }

    // V2 – profiles no longer include accentColorPreference (now only in settings)
    struct BackupPayloadV2: Codable {
        struct BackupProfile: Codable {
            var id: UUID
            var name: String
            var monitors: [Monitor]
            var isActive: Bool
            var order: Int
            var overlayOpacity: Double
            var tileOverlayOpacity: Double
        }
        var version: Int
        var createdAt: Date
        var profiles: [BackupProfile]
        var settings: BackupPayload.Settings
    }

    // V3 – overlayOpacity & tileOverlayOpacity moved to settings (removed from each profile)
    struct BackupPayloadV3: Codable {
        struct BackupProfile: Codable {
            var id: UUID
            var name: String
            var monitors: [Monitor]
            var isActive: Bool
            var order: Int
        }
        var version: Int
        var createdAt: Date
        var profiles: [BackupProfile]
        var settings: BackupPayload.Settings
    }

    func backup(profiles: [Profile], completion: @escaping (Bool, String) -> Void) {
    let payload = makePayloadV3(profiles: profiles)
        guard let jsonData = try? encoder().encode(payload),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            completion(false, "Backup Failed! Could not encode backup payload")
            self.debugStore.addMessage(
                source: "BackupService",
                message: "Backup Failed! Could not encode backup payload",
                group: "Error"
            )
            return
        }

        showSaveFileDialog(
            defaultFilename: generateBackupFilename(),
            allowedTypes: [.json]
        ) { url in
            guard let url = url else { return }
            do {
                try jsonString.write(to: url, atomically: true, encoding: .utf8)
                completion(true, "Profile data has been backed up successfully.")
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
            title: "Select TilesWM Backup File",
            message: "Choose a TilesWM backup file to restore",
            allowedTypes: [UTType(filenameExtension: "json")!]
        ) { url in
            guard let url = url else { return }

            do {
                let data = try Data(contentsOf: url)
                let decoder = JSONDecoder()
                // Try new payload first
                if let payloadV3 = try? decoder.decode(BackupPayloadV3.self, from: data) {
                    let accent = payloadV3.settings.accentColorPreference ?? .system
                    let overlay = payloadV3.settings.overlayOpacity ?? DefaultConfiguration.overlayOpacity
                    let tileOverlay = payloadV3.settings.tileOverlayOpacity ?? DefaultConfiguration.tileOverlayOpacity
                    let reconstructed = payloadV3.profiles.map { bp in
                        Profile(
                            id: bp.id,
                            name: bp.name,
                            monitors: bp.monitors,
                            isActive: bp.isActive,
                            order: bp.order,
                            accentColorPreference: accent,
                            overlayOpacity: overlay,
                            tileOverlayOpacity: tileOverlay
                        )
                    }
                    self.applySettings(from: payloadV3.settings)
                    // After applying settings, ensure all profiles adopt overlay values
                    completion(.success(reconstructed.map { p in
                        var copy = p; copy.overlayOpacity = overlay; copy.tileOverlayOpacity = tileOverlay; return copy }) )
                    self.debugStore.addMessage(
                        source: "BackupService",
                        message: "Backup (v\(payloadV3.version)) restored: profiles + settings (V3)",
                        group: "Informal"
                    )
                } else if let payloadV2 = try? decoder.decode(BackupPayloadV2.self, from: data) {
                    // Map stripped profiles back to full Profile objects, injecting accent preference globally
                    let accent = payloadV2.settings.accentColorPreference ?? .system
                    let reconstructed = payloadV2.profiles.map { bp in
                        Profile(
                            id: bp.id,
                            name: bp.name,
                            monitors: bp.monitors,
                            isActive: bp.isActive,
                            order: bp.order,
                            accentColorPreference: accent,
                            overlayOpacity: bp.overlayOpacity,
                            tileOverlayOpacity: bp.tileOverlayOpacity
                        )
                    }
                    self.applySettings(from: payloadV2.settings)
                    completion(.success(reconstructed))
                    self.debugStore.addMessage(
                        source: "BackupService",
                        message: "Backup (v\(payloadV2.version)) restored: profiles + settings (V2)",
                        group: "Informal"
                    )
                } else if var payload = try? decoder.decode(BackupPayload.self, from: data) {
                    // Inject accentColorPreference into active profile (or first) if present
                    if let pref = payload.settings.accentColorPreference {
                        if let idx = payload.profiles.firstIndex(where: { $0.isActive }) {
                            payload.profiles[idx].accentColorPreference = pref
                        } else if !payload.profiles.isEmpty {
                            payload.profiles[0].accentColorPreference = pref
                        }
                    }
                    self.applySettings(from: payload.settings)
                    completion(.success(payload.profiles))
                    self.debugStore.addMessage(
                        source: "BackupService",
                        message: "Backup (v\(payload.version)) restored: profiles + settings",
                        group: "Informal"
                    )
                } else {
                    // Fallback to legacy array-of-profiles format
                    let profiles = try decoder.decode([Profile].self, from: data)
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

    private func applySettings(from settings: BackupPayload.Settings) {
        let globalStore = GlobalStore.shared
        globalStore.updateUtilityKey(settings.utilityKey)
        globalStore.updateDebounceDelay(settings.debounceDelay)
    globalStore.updateProfileManagerShortcut(settings.profileManagerShortcut)
        if let lang = settings.language { globalStore.updateLanguage(lang) }
    if let basic = settings.isBasicDebugEnabled { globalStore.updateBasicDebugEnabled(basic) }
    globalStore.updateDebugState(settings.isAdvancedDebugEnabled)
        if let pref = settings.accentColorPreference {
            if let active = ProfileStore.shared.activeProfile {
                var modified = active
                modified.accentColorPreference = pref
                ProfileStore.shared.updateProfile(modified)
            }
            ColorStore.shared.updateAccentColor(for: pref)
        }
        if let overlay = settings.overlayOpacity, let tile = settings.tileOverlayOpacity {
            // Apply to all profiles for consistency since these settings are now global-level
            let profileStore = ProfileStore.shared
            profileStore.profiles.forEach { profile in
                var p = profile
                p.overlayOpacity = overlay
                p.tileOverlayOpacity = tile
                profileStore.updateProfile(p)
            }
        }
    }

    private func generateBackupFilename() -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd-HH-mm-ss"
        return "tileswm-backup-\(dateFormatter.string(from: Date())).json"
    }

    // MARK: - Public Helpers (Preview / Future evolutions)
    // V1 builder (kept for potential future tooling/tests; not used for new exports)
    func makePayload(profiles: [Profile]) -> BackupPayload {
        let g = globalStore.global
        let activeAccent = ProfileStore.shared.activeProfile?.accentColorPreference
        // Create shallow copies of profiles with accentColorPreference stripped (to avoid duplication)
        let sanitizedProfiles: [Profile] = profiles.map { p in
            var copy = p
            // Neutral placeholder so encoding does not leak chosen color twice; choose .system
            copy.accentColorPreference = .system
            return copy
        }
        let settings = BackupPayload.Settings(
            utilityKey: g.utilityKey,
            debounceDelay: g.debounceDelay,
            profileManagerShortcut: g.profileManagerShortcut,
            language: g.language,
            isAdvancedDebugEnabled: g.isAdvancedDebugEnabled,
            isBasicDebugEnabled: g.isBasicDebugEnabled,
            accentColorPreference: activeAccent
        )
        return BackupPayload(
            version: 1,
            createdAt: Date(),
            profiles: sanitizedProfiles,
            settings: settings
        )
    }

    // V2 builder (current)
    func makePayloadV2(profiles: [Profile]) -> BackupPayloadV2 {
        let g = globalStore.global
        let activeAccent = ProfileStore.shared.activeProfile?.accentColorPreference
        let strippedProfiles: [BackupPayloadV2.BackupProfile] = profiles.map { p in
            .init(
                id: p.id,
                name: p.name,
                monitors: p.monitors,
                isActive: p.isActive,
                order: p.order,
                overlayOpacity: p.overlayOpacity,
                tileOverlayOpacity: p.tileOverlayOpacity
            )
        }
        let settings = BackupPayload.Settings(
            utilityKey: g.utilityKey,
            debounceDelay: g.debounceDelay,
            profileManagerShortcut: g.profileManagerShortcut,
            language: g.language,
            isAdvancedDebugEnabled: g.isAdvancedDebugEnabled,
            isBasicDebugEnabled: g.isBasicDebugEnabled,
            accentColorPreference: activeAccent
        )
        return BackupPayloadV2(
            version: 2,
            createdAt: Date(),
            profiles: strippedProfiles,
            settings: settings
        )
    }

    // V3 builder (current)
    func makePayloadV3(profiles: [Profile]) -> BackupPayloadV3 {
        let g = globalStore.global
        let activeAccent = ProfileStore.shared.activeProfile?.accentColorPreference
        let overlay = ProfileStore.shared.activeProfile?.overlayOpacity ?? profiles.first?.overlayOpacity ?? DefaultConfiguration.overlayOpacity
        let tileOverlay = ProfileStore.shared.activeProfile?.tileOverlayOpacity ?? profiles.first?.tileOverlayOpacity ?? DefaultConfiguration.tileOverlayOpacity
        let strippedProfiles: [BackupPayloadV3.BackupProfile] = profiles.map { p in
            .init(
                id: p.id,
                name: p.name,
                monitors: p.monitors,
                isActive: p.isActive,
                order: p.order
            )
        }
        let settings = BackupPayload.Settings(
            utilityKey: g.utilityKey,
            debounceDelay: g.debounceDelay,
            profileManagerShortcut: g.profileManagerShortcut,
            language: g.language,
            isAdvancedDebugEnabled: g.isAdvancedDebugEnabled,
            isBasicDebugEnabled: g.isBasicDebugEnabled,
            accentColorPreference: activeAccent,
            overlayOpacity: overlay,
            tileOverlayOpacity: tileOverlay
        )
        return BackupPayloadV3(
            version: 3,
            createdAt: Date(),
            profiles: strippedProfiles,
            settings: settings
        )
    }

    func encoder() -> JSONEncoder {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return enc
    }
}
