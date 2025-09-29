import Foundation
import UniformTypeIdentifiers

class BackupService {
    static let shared = BackupService()
    private let debugStore: DebugStore
    private let globalStore = GlobalStore.shared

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
        }
        struct Settings: Codable {
            var accentColorPreference: AccentColorPreference?
            var debounceDelay: Double
            var isAdvancedDebugEnabled: Bool
            var isBasicDebugEnabled: Bool?
            var language: Language?
            var overlayOpacity: Double?
            var profileManagerShortcut: ProfileManagerShortcut?
            var tileOverlayOpacity: Double?
            var utilityKey: UtilityKey

            enum CodingKeys: String, CodingKey {
                case accentColorPreference
                case debounceDelay
                case isAdvancedDebugEnabled
                case isBasicDebugEnabled
                case language
                case overlayOpacity
                case profileManagerShortcut
                case tileOverlayOpacity
                case utilityKey
                // legacy key still recognized on decode for advanced debug
                case isDebug
            }

            init(accentColorPreference: AccentColorPreference?, debounceDelay: Double, isAdvancedDebugEnabled: Bool, isBasicDebugEnabled: Bool?, language: Language?, overlayOpacity: Double?, profileManagerShortcut: ProfileManagerShortcut?, tileOverlayOpacity: Double?, utilityKey: UtilityKey) {
                self.accentColorPreference = accentColorPreference
                self.debounceDelay = debounceDelay
                self.isAdvancedDebugEnabled = isAdvancedDebugEnabled
                self.isBasicDebugEnabled = isBasicDebugEnabled
                self.language = language
                self.overlayOpacity = overlayOpacity
                self.profileManagerShortcut = profileManagerShortcut
                self.tileOverlayOpacity = tileOverlayOpacity
                self.utilityKey = utilityKey
            }

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                accentColorPreference = try c.decodeIfPresent(AccentColorPreference.self, forKey: .accentColorPreference)
                debounceDelay = try c.decode(Double.self, forKey: .debounceDelay)
                if let adv = try c.decodeIfPresent(Bool.self, forKey: .isAdvancedDebugEnabled) {
                    isAdvancedDebugEnabled = adv
                } else {
                    isAdvancedDebugEnabled = try c.decodeIfPresent(Bool.self, forKey: .isDebug) ?? false
                }
                isBasicDebugEnabled = try c.decodeIfPresent(Bool.self, forKey: .isBasicDebugEnabled)
                language = try c.decodeIfPresent(Language.self, forKey: .language)
                overlayOpacity = try c.decodeIfPresent(Double.self, forKey: .overlayOpacity)
                profileManagerShortcut = try c.decodeIfPresent(ProfileManagerShortcut.self, forKey: .profileManagerShortcut)
                tileOverlayOpacity = try c.decodeIfPresent(Double.self, forKey: .tileOverlayOpacity)
                utilityKey = try c.decode(UtilityKey.self, forKey: .utilityKey)
            }

            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encodeIfPresent(accentColorPreference, forKey: .accentColorPreference)
                try c.encode(debounceDelay, forKey: .debounceDelay)
                try c.encode(isAdvancedDebugEnabled, forKey: .isAdvancedDebugEnabled)
                try c.encodeIfPresent(isBasicDebugEnabled, forKey: .isBasicDebugEnabled)
                try c.encodeIfPresent(language, forKey: .language)
                try c.encodeIfPresent(overlayOpacity, forKey: .overlayOpacity)
                try c.encodeIfPresent(profileManagerShortcut, forKey: .profileManagerShortcut)
                try c.encodeIfPresent(tileOverlayOpacity, forKey: .tileOverlayOpacity)
                try c.encode(utilityKey, forKey: .utilityKey)
                // Intentionally do not encode legacy isDebug key
            }
        }
        var createdAt: Date
        var profiles: [BackupProfile]
        var settings: Settings
        var version: Int
    }

    func backup(profiles: [Profile], completion: @escaping (Bool, String) -> Void) {
        let payload = makeUnifiedPayload(profiles: profiles)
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
                if let unified = try? decoder.decode(BackupPayload.self, from: data) {
                    let accent = unified.settings.accentColorPreference ?? .system
                    let overlay = unified.settings.overlayOpacity ?? DefaultConfiguration.overlayOpacity
                    let tileOverlay = unified.settings.tileOverlayOpacity ?? DefaultConfiguration.tileOverlayOpacity
                    let reconstructed = unified.profiles.map { bp in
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
                    self.applySettings(from: unified.settings)
                    completion(.success(reconstructed))
                    self.debugStore.addMessage(
                        source: "BackupService",
                        message: "Backup (v1) restored",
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

    // Unified builder
    func makeUnifiedPayload(profiles: [Profile]) -> BackupPayload {
        let g = globalStore.global
        let accent = ProfileStore.shared.activeProfile?.accentColorPreference
        let overlay = ProfileStore.shared.activeProfile?.overlayOpacity ?? profiles.first?.overlayOpacity ?? DefaultConfiguration.overlayOpacity
        let tileOverlay = ProfileStore.shared.activeProfile?.tileOverlayOpacity ?? profiles.first?.tileOverlayOpacity ?? DefaultConfiguration.tileOverlayOpacity
        let compactProfiles: [BackupPayload.BackupProfile] = profiles.map { p in
            .init(id: p.id, isActive: p.isActive, monitors: p.monitors, name: p.name, order: p.order)
        }
        let settings = BackupPayload.Settings(
            accentColorPreference: accent,
            debounceDelay: g.debounceDelay,
            isAdvancedDebugEnabled: g.isAdvancedDebugEnabled,
            isBasicDebugEnabled: g.isBasicDebugEnabled,
            language: g.language,
            overlayOpacity: overlay,
            profileManagerShortcut: g.profileManagerShortcut,
            tileOverlayOpacity: tileOverlay,
            utilityKey: g.utilityKey
        )
        return BackupPayload(
            createdAt: Date(),
            profiles: compactProfiles,
            settings: settings,
            version: 1
        )
    }

    func encoder() -> JSONEncoder {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return enc
    }
}
