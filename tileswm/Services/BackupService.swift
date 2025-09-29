import Foundation
import UniformTypeIdentifiers

class BackupService {
    static let shared = BackupService()
    private let debugStore: DebugStore
    private let globalStore = GlobalStore.shared

    private init() {
        self.debugStore = DebugStore.shared
    }

    // Container written to disk so we can evolve structure.
    struct BackupPayload: Codable {
        struct Settings: Codable {
            var utilityKey: UtilityKey
            var debounceDelay: Double
            var profileManagerShortcut: ProfileManagerShortcut?
            var language: Language?
            var isAdvancedDebugEnabled: Bool
            var isBasicDebugEnabled: Bool?
            // Backward compatibility for legacy key
            enum CodingKeys: String, CodingKey { case utilityKey, debounceDelay, profileManagerShortcut, language, isAdvancedDebugEnabled, isBasicDebugEnabled, isDebug }
            init(utilityKey: UtilityKey, debounceDelay: Double, profileManagerShortcut: ProfileManagerShortcut?, language: Language?, isAdvancedDebugEnabled: Bool, isBasicDebugEnabled: Bool?) {
                self.utilityKey = utilityKey
                self.debounceDelay = debounceDelay
                self.profileManagerShortcut = profileManagerShortcut
                self.language = language
                self.isAdvancedDebugEnabled = isAdvancedDebugEnabled
                self.isBasicDebugEnabled = isBasicDebugEnabled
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
            }
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(utilityKey, forKey: .utilityKey)
                try c.encode(debounceDelay, forKey: .debounceDelay)
                try c.encode(profileManagerShortcut, forKey: .profileManagerShortcut)
                try c.encode(language, forKey: .language)
                try c.encode(isAdvancedDebugEnabled, forKey: .isAdvancedDebugEnabled)
                try c.encode(isBasicDebugEnabled, forKey: .isBasicDebugEnabled)
            }
        }
        var version: Int
        var createdAt: Date
        var profiles: [Profile]
        var settings: Settings
    }

    func backup(profiles: [Profile], completion: @escaping (Bool, String) -> Void) {
        let payload = makePayload(profiles: profiles)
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
                if let payload = try? decoder.decode(BackupPayload.self, from: data) {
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
    }

    private func generateBackupFilename() -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd-HH-mm-ss"
        return "tileswm-backup-\(dateFormatter.string(from: Date())).json"
    }

    // MARK: - Public Helpers (Preview / Future evolutions)
    func makePayload(profiles: [Profile]) -> BackupPayload {
        let g = globalStore.global
        let settings = BackupPayload.Settings(
            utilityKey: g.utilityKey,
            debounceDelay: g.debounceDelay,
            profileManagerShortcut: g.profileManagerShortcut,
            language: g.language,
            isAdvancedDebugEnabled: g.isAdvancedDebugEnabled,
            isBasicDebugEnabled: g.isBasicDebugEnabled
        )
        return BackupPayload(
            version: 1,
            createdAt: Date(),
            profiles: profiles,
            settings: settings
        )
    }

    func encoder() -> JSONEncoder {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return enc
    }
}
