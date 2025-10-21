import Foundation
import SQLite
import Security

// MARK: - Notifications
extension Notification.Name {
    static let databaseDidReset = Notification.Name("dev.steinhorst.tileswm.database.reset")
    static let databaseProfilesDidChange = Notification.Name("dev.steinhorst.tileswm.database.profilesChanged")
    static let databaseSettingsDidChange = Notification.Name("dev.steinhorst.tileswm.database.settingsChanged")
    static let databaseDebugMessageInserted = Notification.Name("dev.steinhorst.tileswm.database.debugMessageInserted")
}

enum DatabaseServiceError: Error {
    case invalidDatabasePath
    case corruptionDetected
    case migrationFailed
    case recordNotFound
    case encodingFailure
    case decodingFailure
    case secureDeleteFailed
}

final class DatabaseService {
    static let shared = DatabaseService()

    private enum SchemaVersion: Int64 {
        case v1 = 1, v2 = 2, v3 = 3, v4 = 4, v5 = 5, v6 = 6, v7 = 7, v8 = 8, v9 = 9, v10 = 10, v11 = 11, v12 = 12
    }

    private let fileManager = FileManager.default
    private let writerQueue = DispatchQueue(label: "dev.steinhorst.tileswm.db.writer", qos: .userInitiated)
    private let readerQueue = DispatchQueue(label: "dev.steinhorst.tileswm.db.reader", qos: .userInitiated, attributes: .concurrent)
    private var pool: ConnectionPool
    private(set) var databaseURL: URL
    private let debugSessionIdentifier = UUID().uuidString

    // Debug predicate supplied by DebugStore to honour advanced debug toggle
    private var shouldRecordDebugMessages: () -> Bool = { false }

    // MARK: - Table Definitions
    private let settingsTable = Table("settings")
    private let profilesTable = Table("profiles")
    private let monitorsTable = Table("monitors")
    private let tilesTable = Table("tiles")
    private let debugMessagesTable = Table("debug_messages")

    // Settings columns
    private let settingsId = Expression<Int64>("id")
    private let settingsAccent = Expression<String>("accent_color_preference")
    private let settingsDebounce = Expression<Double>("debounce_delay")
    private let settingsAdvancedDebug = Expression<Bool>("is_advanced_debug_enabled")
    private let settingsAdvancedDebugActivatedAt = Expression<Double?>("advanced_debug_activated_at")
    private let settingsBasicDebug = Expression<Bool>("is_basic_debug_enabled")
    private let settingsLanguage = Expression<String>("display_language")
    private let settingsOverlayOpacity = Expression<Double>("overlay_opacity")
    private let settingsPreviousProfileShortcut = Expression<String?>("previous_profile_shortcut")
    private let settingsNextProfileShortcut = Expression<String?>("next_profile_shortcut")
    private let settingsTileOverlay = Expression<Double>("tile_overlay_opacity")
    private let settingsUtilityKey = Expression<String>("utility_key")
    private let settingsDeactivationKey = Expression<String?>("deactivation_key")
    private let settingsViewHeight = Expression<Double?>("settings_view_height")
    private let settingsViewPosition = Expression<String?>("settings_view_position")
    private let settingsSuppressOnboarding = Expression<Bool>("suppress_onboarding")
    private let settingsAnimationsDisabled = Expression<Bool>("animations_disabled")
    private let settingsUpdatedAt = Expression<Date>("updated_at")

    // Profiles columns
    private let profileId = Expression<String>("id")
    private let profileName = Expression<String>("name")
    private let profileOrder = Expression<Int>("display_order")
    private let profileIsActive = Expression<Bool>("is_active")
    private let profileOverlay = Expression<Double>("overlay_opacity")
    private let profileTileOverlay = Expression<Double>("tile_overlay_opacity")
    private let profileUtilityKeyOverride = Expression<String?>("utility_key_override")
    private let profileAccentOverride = Expression<String?>("accent_color_override")

    // Monitors columns
    private let monitorId = Expression<String>("id")
    private let monitorProfileId = Expression<String>("profile_id")
    private let monitorDevice = Expression<String>("device")
    private let monitorWidth = Expression<Double>("total_width")
    private let monitorHeight = Expression<Double>("total_height")
    private let monitorFrameX = Expression<Double>("frame_x")
    private let monitorFrameY = Expression<Double>("frame_y")
    private let monitorConnected = Expression<Bool>("is_connected")

    // Tiles columns
    private let tileId = Expression<String>("id")
    private let tileMonitorId = Expression<String>("monitor_id")
    private let tileStartX = Expression<Double>("start_x")
    private let tileStartY = Expression<Double>("start_y")
    private let tileEndX = Expression<Double>("end_x")
    private let tileEndY = Expression<Double>("end_y")
    private let tileZIndex = Expression<Int>("z_index")
    private let tileSize = Expression<String>("size")

    // Debug columns
    private let debugId = Expression<String>("id")
    private let debugSource = Expression<String>("source")
    private let debugMessage = Expression<String>("message")
    private let debugGroup = Expression<String>("group_name")
    private let debugSession = Expression<String>("session")
    private let debugDate = Expression<Double>("date")

    // MARK: - Initialisation
    private init() {
        do {
            let supportDirectory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            guard let appSupportURL = supportDirectory else { throw DatabaseServiceError.invalidDatabasePath }
            let bundleIdentifier = Bundle.main.bundleIdentifier ?? "dev.steinhorst.tileswm"
            let dbDirectory = appSupportURL.appendingPathComponent(bundleIdentifier, isDirectory: true)
            if !fileManager.fileExists(atPath: dbDirectory.path) {
                try fileManager.createDirectory(at: dbDirectory, withIntermediateDirectories: true)
            }
            try? fileManager.setAttributes([
                .posixPermissions: NSNumber(value: 0o700)
            ], ofItemAtPath: dbDirectory.path)
            var directoryURL = dbDirectory
            var resourceValues = URLResourceValues()
            resourceValues.isExcludedFromBackup = true
            try? directoryURL.setResourceValues(resourceValues)
            let dbURL = dbDirectory.appendingPathComponent("tileswm.sqlite3")
            databaseURL = dbURL
            Self.migrateLegacyDatabaseIfNeeded(bundleIdentifier: bundleIdentifier, fileManager: fileManager, to: dbURL)
            do {
                pool = try ConnectionPool(path: dbURL.path)
            } catch {
                try? fileManager.removeItem(at: dbURL)
                let walURL = URL(fileURLWithPath: dbURL.path + "-wal")
                let shmURL = URL(fileURLWithPath: dbURL.path + "-shm")
                try? fileManager.removeItem(at: walURL)
                try? fileManager.removeItem(at: shmURL)
                pool = try ConnectionPool(path: dbURL.path)
            }
            try applyMigrationsIfNeeded()
            try? fileManager.setAttributes([
                .posixPermissions: NSNumber(value: 0o600)
            ], ofItemAtPath: dbURL.path)
            do {
                try performIntegrityCheck()
            } catch DatabaseServiceError.corruptionDetected {
                try recoverFromCorruption()
            }
            // Remove all debug messages that are not from "today" (local calendar day) on startup
            purgeDebugMessagesNotFromToday()
            logJournalModeIfFallback(reason: "initialising database")
            recordDebugEvent(source: "DatabaseService", message: "Database ready at path: \(dbURL.path)", group: "Lifecycle")
        } catch {
            fatalError("Database initialisation failed: \(error)")
        }
    }

    func registerDebugRecordingPredicate(_ predicate: @escaping () -> Bool) {
        shouldRecordDebugMessages = predicate
    }

    // MARK: - Settings
    func loadSettings() throws -> AppSettings {
        var loadedSettings: AppSettings?
        var capturedError: Error?

        readerQueue.sync {
            do {
                loadedSettings = try pool.withReader { db in
                    guard let row = try db.pluck(settingsTable.limit(1)) else { return nil }
                    return try decodeSettings(from: row)
                }
            } catch {
                capturedError = error
            }
        }

        if let error = capturedError { throw error }
        if let loadedSettings { return loadedSettings }

        let defaults = AppSettings.defaults()
        try persist(settings: defaults)
        return defaults
    }

    func persist(settings: AppSettings) throws {
        try writerQueue.sync {
            try pool.withWriter { db in
                try db.transaction {
                    if try db.run(settingsTable.update(
                        settingsAccent <- settings.accentColorPreference.rawValue,
                        settingsDebounce <- min(max(settings.debounceDelay, 0.0), 1.0),
                        settingsAdvancedDebug <- settings.isAdvancedDebugEnabled,
                        settingsAdvancedDebugActivatedAt <- settings.advancedDebugActivationDate?.timeIntervalSince1970,
                        settingsBasicDebug <- settings.isBasicDebugEnabled,
                        settingsLanguage <- settings.displayLanguage.rawValue,
                        settingsOverlayOpacity <- settings.overlayOpacity,
                        settingsPreviousProfileShortcut <- encodeShortcut(settings.previousProfileShortcut),
                        settingsNextProfileShortcut <- encodeShortcut(settings.nextProfileShortcut),
                        settingsTileOverlay <- settings.tileOverlayOpacity,
                        settingsUtilityKey <- settings.utilityKey.rawValue,
                        settingsDeactivationKey <- settings.deactivationKey?.rawValue,
                        settingsViewHeight <- settings.settingsViewHeight,
                        settingsViewPosition <- encodeSettingsWindowPosition(settings.settingsViewPosition),
                        settingsSuppressOnboarding <- settings.suppressOnboarding,
                        settingsAnimationsDisabled <- settings.animationsDisabled,
                        settingsUpdatedAt <- Date()
                    )) == 0 {
                        try insertSettings(settings, using: db)
                    }
                }
            }
        }
        recordDebugEvent(source: "DatabaseService", message: "Updated settings", group: "Settings")
        NotificationCenter.default.post(name: .databaseSettingsDidChange, object: nil)
    }

    func resetSettingsToDefaults() throws -> AppSettings {
        let defaults = AppSettings.defaults()
        try persist(settings: defaults)
        return defaults
    }

    // MARK: - Profiles CRUD
    func fetchProfiles() throws -> [Profile] {
        try readerQueue.sync {
            try pool.withReader { db in
                var profilesById: [UUID: Profile] = [:]
                for row in try db.prepare(profilesTable.order(profileOrder.asc)) {
                    guard let uuid = UUID(uuidString: row[profileId]) else { continue }
                    let utilityOverride = UtilityKey.fromPersistedString(row[profileUtilityKeyOverride])
                    let accentOverride = row[profileAccentOverride].flatMap(AccentColorPreference.init(rawValue:))
                    let profile = Profile(
                        id: uuid,
                        name: row[profileName],
                        monitors: [],
                        isActive: row[profileIsActive],
                        order: row[profileOrder],
                        overlayOpacity: row[profileOverlay],
                        tileOverlayOpacity: row[profileTileOverlay],
                        utilityKeyOverride: utilityOverride,
                        accentColorOverride: accentOverride
                    )
                    profilesById[uuid] = profile
                }

                if profilesById.isEmpty { return [] }

                var monitorsByProfile: [UUID: [Monitor]] = [:]
                for row in try db.prepare(monitorsTable) {
                    guard
                        let monitorUUID = UUID(uuidString: row[monitorId]),
                        let profileUUID = UUID(uuidString: row[monitorProfileId]),
                        profilesById[profileUUID] != nil
                    else { continue }

                    let monitor = Monitor(
                        id: monitorUUID,
                        device: row[monitorDevice],
                        totalWidth: row[monitorWidth],
                        totalHeight: row[monitorHeight],
                        frameX: row[monitorFrameX],
                        frameY: row[monitorFrameY],
                        tiles: [],
                        isConnected: row[monitorConnected]
                    )
                    monitorsByProfile[profileUUID, default: []].append(monitor)
                }

                var tilesByMonitor: [UUID: [Tile]] = [:]
                for row in try db.prepare(tilesTable) {
                    guard let monitorUUID = UUID(uuidString: row[tileMonitorId]) else { continue }
                    let tileUUID = UUID(uuidString: row[tileId]) ?? UUID()
                    let tile = Tile(
                        id: tileUUID,
                        startX: row[tileStartX],
                        startY: row[tileStartY],
                        endX: row[tileEndX],
                        endY: row[tileEndY],
                        zIndex: row[tileZIndex],
                        size: row[tileSize]
                    )
                    tilesByMonitor[monitorUUID, default: []].append(tile)
                }

                // Attach tiles to monitors and monitors to profiles preserving order
                var assembled: [Profile] = []
                let sortedProfiles = profilesById.values.sorted { $0.order < $1.order }
                for var profile in sortedProfiles {
                    var profileMonitors = monitorsByProfile[profile.id] ?? []
                    profileMonitors = profileMonitors.sorted { $0.device < $1.device }
                    profileMonitors = profileMonitors.map { monitor in
                        var mutableMonitor = monitor
                        mutableMonitor.tiles = tilesByMonitor[monitor.id] ?? []
                        return mutableMonitor
                    }
                    profile.monitors = profileMonitors
                    assembled.append(profile)
                }
                return assembled
            }
        }
    }

    func insertProfile(_ profile: Profile) throws {
        try writerQueue.sync {
            try pool.withWriter { db in
                try db.transaction {
                    try db.run(profilesTable.insert(
                        profileId <- profile.id.uuidString,
                        profileName <- profile.name,
                        profileOrder <- profile.order,
                        profileIsActive <- profile.isActive,
                        profileOverlay <- profile.overlayOpacity,
                        profileTileOverlay <- profile.tileOverlayOpacity,
                        profileUtilityKeyOverride <- profile.utilityKeyOverride?.rawValue,
                        profileAccentOverride <- profile.accentColorOverride?.rawValue
                    ))
                    try persistMonitors(profile.monitors, forProfile: profile.id, using: db)
                }
            }
        }
        recordDebugEvent(source: "DatabaseService", message: "Inserted new profile with id: \(profile.id.uuidString)", group: "Profiles")
        NotificationCenter.default.post(name: .databaseProfilesDidChange, object: nil)
    }

    func updateProfile(_ profile: Profile) throws {
        try writerQueue.sync {
            try pool.withWriter { db in
                try db.transaction {
                    let filter = profilesTable.filter(profileId == profile.id.uuidString)
                    guard try db.run(filter.update(
                        profileName <- profile.name,
                        profileOrder <- profile.order,
                        profileOverlay <- profile.overlayOpacity,
                        profileTileOverlay <- profile.tileOverlayOpacity,
                        profileUtilityKeyOverride <- profile.utilityKeyOverride?.rawValue,
                        profileAccentOverride <- profile.accentColorOverride?.rawValue
                    )) > 0 else {
                        throw DatabaseServiceError.recordNotFound
                    }
                    try deleteMonitors(forProfileId: profile.id, using: db)
                    try persistMonitors(profile.monitors, forProfile: profile.id, using: db)
                }
            }
        }
        recordDebugEvent(source: "DatabaseService", message: "Updated profile with id: \(profile.id.uuidString)", group: "Profiles")
        NotificationCenter.default.post(name: .databaseProfilesDidChange, object: nil)
    }

    func deleteProfile(_ id: UUID) throws {
        try writerQueue.sync {
            try pool.withWriter { db in
                try db.transaction {
                    try deleteMonitors(forProfileId: id, using: db)
                    let filter = profilesTable.filter(profileId == id.uuidString)
                    guard try db.run(filter.delete()) > 0 else {
                        throw DatabaseServiceError.recordNotFound
                    }
                }
            }
        }
        recordDebugEvent(source: "DatabaseService", message: "Deleted profile with id: \(id.uuidString)", group: "Profiles")
        NotificationCenter.default.post(name: .databaseProfilesDidChange, object: nil)
    }

    func reorderProfiles(_ profiles: [Profile]) throws {
        try writerQueue.sync {
            try pool.withWriter { db in
                try db.transaction {
                    for profile in profiles {
                        let filter = profilesTable.filter(profileId == profile.id.uuidString)
                        _ = try db.run(filter.update(profileOrder <- profile.order))
                    }
                }
            }
        }
        recordDebugEvent(source: "DatabaseService", message: "Reordered profiles", group: "Profiles")
        NotificationCenter.default.post(name: .databaseProfilesDidChange, object: nil)
    }

    // Profile-specific accent and utility overrides are persisted directly on the profiles table (schema v11).

    func setActiveProfile(_ id: UUID?) throws {
        try writerQueue.sync {
            try pool.withWriter { db in
                try db.transaction {
                    try db.run(profilesTable.update(profileIsActive <- false))
                    if let id {
                        let filter = profilesTable.filter(profileId == id.uuidString)
                        _ = try db.run(filter.update(profileIsActive <- true))
                    }
                }
            }
        }
        recordDebugEvent(source: "DatabaseService", message: "Set active profile to: \(id?.uuidString ?? "none")", group: "Profiles")
        NotificationCenter.default.post(name: .databaseProfilesDidChange, object: nil)
    }

    func wipeProfiles() throws {
        try writerQueue.sync {
            try pool.withWriter { db in
                try db.transaction {
                    try db.run(tilesTable.delete())
                    try db.run(monitorsTable.delete())
                    try db.run(profilesTable.delete())
                }
            }
        }
        recordDebugEvent(source: "DatabaseService", message: "Wiped all profiles", group: "Profiles")
        NotificationCenter.default.post(name: .databaseProfilesDidChange, object: nil)
    }

    // MARK: - Debug Messages
    func insertDebugMessage(_ message: DebugMessage) {
        guard shouldRecordDebugMessages() else { return }
        writerQueue.async { [weak self] in
            guard let self else { return }
            do {
                try self.pool.withWriter { db in
                    try db.run(self.debugMessagesTable.insert(
                        self.debugId <- message.id.uuidString,
                        self.debugSource <- message.source,
                        self.debugMessage <- message.message,
                        self.debugGroup <- message.group,
                        self.debugSession <- message.session,
                        self.debugDate <- message.date.timeIntervalSince1970
                    ))
                }
                NotificationCenter.default.post(name: .databaseDebugMessageInserted, object: message)
            } catch {
                // Failing to persist debug messages must never crash the UI; ignore errors silently for now.
            }
        }
    }

    func fetchDebugMessages(limit: Int? = nil, newestFirst: Bool = false) -> [DebugMessage] {
        readerQueue.sync {
            do {
                return try pool.withReader { db in
                    var query = debugMessagesTable.order(newestFirst ? debugDate.desc : debugDate.asc)
                    if let limit {
                        query = query.limit(limit)
                    }
                    var results: [DebugMessage] = []
                    results.reserveCapacity(limit ?? 64)
                    for row in try db.prepare(query) {
                        guard let uuid = UUID(uuidString: row[debugId]) else { continue }
                        let message = DebugMessage(
                            id: uuid,
                            session: row[debugSession],
                            source: row[debugSource],
                            message: row[debugMessage],
                            group: row[debugGroup],
                            date: Date(timeIntervalSince1970: row[debugDate])
                        )
                        results.append(message)
                    }
                    if newestFirst {
                        results.reverse()
                    }
                    return results
                }
            } catch {
                return []
            }
        }
    }

    func purgeDebugMessages() {
        writerQueue.async { [weak self] in
            guard let self else { return }
            do {
                try self.pool.withWriter { db in
                    try db.run(self.debugMessagesTable.delete())
                }
            } catch {
                // Ignore errors silently to avoid cascading failures in debug UI
            }
        }
    }

    // Purge all debug messages that are not from today (local calendar day)
    private func purgeDebugMessagesNotFromToday() {
        writerQueue.sync { [weak self] in
            guard let self else { return }
            do {
                try self.pool.withWriter { db in
                    let calendar = Calendar.current
                    let now = Date()
                    let startOfToday = calendar.startOfDay(for: now)
                    guard let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday) else { return }
                    let startInterval = startOfToday.timeIntervalSince1970
                    let endInterval = startOfTomorrow.timeIntervalSince1970
                    // Delete rows where date < startOfToday OR date >= startOfTomorrow
                    let predicate = (self.debugDate < startInterval) || (self.debugDate >= endInterval)
                    let rowsToDelete = self.debugMessagesTable.filter(predicate)
                    _ = try db.run(rowsToDelete.delete())
                }
            } catch {
                // Silently ignore to avoid impacting startup if purge fails
            }
        }
    }

    // MARK: - Backup / Restore
    func replaceDatabase(settings: AppSettings, profiles: [Profile]) throws {
        try writerQueue.sync {
            try pool.withWriter { db in
                try db.transaction {
                    try db.run(debugMessagesTable.delete())
                    try db.run(tilesTable.delete())
                    try db.run(monitorsTable.delete())
                    try db.run(profilesTable.delete())
                    try db.run(settingsTable.delete())
                    try insertSettings(settings, using: db)
                    for profile in profiles {
                        try db.run(profilesTable.insert(
                            profileId <- profile.id.uuidString,
                            profileName <- profile.name,
                            profileOrder <- profile.order,
                            profileIsActive <- profile.isActive,
                            profileOverlay <- profile.overlayOpacity,
                            profileTileOverlay <- profile.tileOverlayOpacity,
                            profileUtilityKeyOverride <- profile.utilityKeyOverride?.rawValue,
                            profileAccentOverride <- profile.accentColorOverride?.rawValue
                        ))
                        try persistMonitors(profile.monitors, forProfile: profile.id, using: db)
                    }
                }
            }
        }
        recordDebugEvent(source: "DatabaseService", message: "Replaced database from backup", group: "Backup")
        NotificationCenter.default.post(name: .databaseSettingsDidChange, object: nil)
        NotificationCenter.default.post(name: .databaseProfilesDidChange, object: nil)
    }

    func wipeDatabase() throws {
        readerQueue.sync { }
        writerQueue.sync {
            pool.closeAll()
        }
        try secureDeleteFile(at: databaseURL)
        pool = try ConnectionPool(path: databaseURL.path)
        try applyMigrationsIfNeeded()
        logJournalModeIfFallback(reason: "reinitialising after wipe")
        try performIntegrityCheck()
        recordDebugEvent(source: "DatabaseService", message: "Wiped database and recreated with defaults", group: "Lifecycle")
        NotificationCenter.default.post(name: .databaseDidReset, object: nil)
    }

    // MARK: - Health
    func performIntegrityCheck() throws {
        try readerQueue.sync {
            try pool.withReader { db in
                if let result = try db.scalar("PRAGMA integrity_check") as? String, result.lowercased() != "ok" {
                    throw DatabaseServiceError.corruptionDetected
                }
            }
        }
    }

    // MARK: - Private Helpers
    private func applyMigrationsIfNeeded() throws {
        try writerQueue.sync {
            try pool.withWriter { db in
                let userVersion = try (db.scalar("PRAGMA user_version") as? Int64) ?? 0
                var currentVersion = userVersion

                if currentVersion < SchemaVersion.v1.rawValue {
                    try createSchemaV1(using: db)
                    try insertSettings(AppSettings.defaults(), using: db)
                    currentVersion = SchemaVersion.v1.rawValue
                    try db.run("PRAGMA user_version = \(SchemaVersion.v1.rawValue)")
                }

                if currentVersion < SchemaVersion.v2.rawValue {
                    try migrateSchemaToV2(using: db)
                    currentVersion = SchemaVersion.v2.rawValue
                    try db.run("PRAGMA user_version = \(SchemaVersion.v2.rawValue)")
                }

                if currentVersion < SchemaVersion.v3.rawValue {
                    try migrateSchemaToV3(using: db)
                    currentVersion = SchemaVersion.v3.rawValue
                    try db.run("PRAGMA user_version = \(SchemaVersion.v3.rawValue)")
                }
                // v4: Invalidate legacy profiles that stored global coordinates. We simply wipe profiles once.
                if currentVersion < SchemaVersion.v4.rawValue {
                    try invalidateLegacyProfiles(using: db)
                    currentVersion = SchemaVersion.v4.rawValue
                    try db.run("PRAGMA user_version = \(SchemaVersion.v4.rawValue)")
                }
                // v5: Remove legacy per-profile accent column; v11 reintroduces scoped overrides with new columns.
                if currentVersion < SchemaVersion.v5.rawValue {
                    try migrateSchemaToV5_RemoveProfileAccent(using: db)
                    currentVersion = SchemaVersion.v5.rawValue
                    try db.run("PRAGMA user_version = \(SchemaVersion.v5.rawValue)")
                }
                if currentVersion < SchemaVersion.v6.rawValue {
                    try migrateSchemaToV6_AddAdvancedDebugActivation(using: db)
                    currentVersion = SchemaVersion.v6.rawValue
                    try db.run("PRAGMA user_version = \(SchemaVersion.v6.rawValue)")
                }
                if currentVersion < SchemaVersion.v7.rawValue {
                    try migrateSchemaToV7_AddGeneralShortcut(using: db)
                    currentVersion = SchemaVersion.v7.rawValue
                    try db.run("PRAGMA user_version = \(SchemaVersion.v7.rawValue)")
                }
                if currentVersion < SchemaVersion.v8.rawValue {
                    try migrateSchemaToV8_AddOnboardingFlag(using: db)
                    currentVersion = SchemaVersion.v8.rawValue
                    try db.run("PRAGMA user_version = \(SchemaVersion.v8.rawValue)")
                }
                if currentVersion < SchemaVersion.v9.rawValue {
                    try migrateSchemaToV9_AddAnimationsDisabled(using: db)
                    currentVersion = SchemaVersion.v9.rawValue
                    try db.run("PRAGMA user_version = \(SchemaVersion.v9.rawValue)")
                }
                if currentVersion < SchemaVersion.v10.rawValue {
                    try migrateSchemaToV10_ReplaceProfileShortcuts(using: db)
                    currentVersion = SchemaVersion.v10.rawValue
                    try db.run("PRAGMA user_version = \(SchemaVersion.v10.rawValue)")
                }
                if currentVersion < SchemaVersion.v11.rawValue {
                    try migrateSchemaToV11_AddProfilePreferenceOverrides(using: db)
                    currentVersion = SchemaVersion.v11.rawValue
                    try db.run("PRAGMA user_version = \(SchemaVersion.v11.rawValue)")
                }
                if currentVersion < SchemaVersion.v12.rawValue {
                    try migrateSchemaToV12_AddDeactivationKey(using: db)
                    currentVersion = SchemaVersion.v12.rawValue
                    try db.run("PRAGMA user_version = \(SchemaVersion.v12.rawValue)")
                }
            }
        }
    }

    private func createSchemaV1(using db: Connection) throws {
        try db.execute("PRAGMA foreign_keys = ON")

        try db.run(settingsTable.create(ifNotExists: true) { table in
            table.column(settingsId, primaryKey: true)
            table.column(settingsAccent)
            table.column(settingsDebounce)
            table.column(settingsAdvancedDebug)
            table.column(settingsAdvancedDebugActivatedAt)
            table.column(settingsBasicDebug)
            table.column(settingsLanguage)
            table.column(settingsOverlayOpacity)
            table.column(settingsPreviousProfileShortcut)
            table.column(settingsNextProfileShortcut)
            table.column(settingsTileOverlay)
            table.column(settingsUtilityKey)
            table.column(settingsDeactivationKey)
            table.column(settingsViewHeight)
            table.column(settingsViewPosition)
            table.column(settingsSuppressOnboarding, defaultValue: DefaultConfiguration.suppressOnboarding)
            table.column(settingsAnimationsDisabled, defaultValue: DefaultConfiguration.animationsDisabled)
            table.column(settingsUpdatedAt)
        })

        try db.run(profilesTable.create(ifNotExists: true) { table in
            table.column(profileId, primaryKey: true)
            table.column(profileName)
            table.column(profileOrder)
            table.column(profileIsActive)
            table.column(profileOverlay)
            table.column(profileTileOverlay)
            table.column(profileUtilityKeyOverride)
            table.column(profileAccentOverride)
        })

        try db.run(monitorsTable.create(ifNotExists: true) { table in
            table.column(monitorId, primaryKey: true)
            table.column(monitorProfileId)
            table.column(monitorDevice)
            table.column(monitorWidth)
            table.column(monitorHeight)
            table.column(monitorFrameX)
            table.column(monitorFrameY)
            table.column(monitorConnected)
            table.foreignKey(monitorProfileId, references: profilesTable, profileId, delete: .cascade)
        })

        try db.run(tilesTable.create(ifNotExists: true) { table in
            table.column(tileId, primaryKey: true)
            table.column(tileMonitorId)
            table.column(tileStartX)
            table.column(tileStartY)
            table.column(tileEndX)
            table.column(tileEndY)
            table.column(tileZIndex)
            table.column(tileSize)
            table.foreignKey(tileMonitorId, references: monitorsTable, monitorId, delete: .cascade)
        })

        try db.run(debugMessagesTable.create(ifNotExists: true) { table in
            table.column(debugId, primaryKey: true)
            table.column(debugSource)
            table.column(debugMessage)
            table.column(debugGroup)
            table.column(debugSession)
            table.column(debugDate)
        })

        try db.run(profilesTable.createIndex(profileIsActive, ifNotExists: true))
        try db.run(monitorsTable.createIndex(monitorProfileId, ifNotExists: true))
        try db.run(tilesTable.createIndex(tileMonitorId, ifNotExists: true))
        try db.run(debugMessagesTable.createIndex(debugDate, ifNotExists: true))
    }

    private func migrateSchemaToV2(using db: Connection) throws {
        var existingColumns: Set<String> = []
        for row in try db.prepare("PRAGMA table_info(settings)") {
            if let name = row[1] as? String {
                existingColumns.insert(name)
            }
        }

        if !existingColumns.contains("settings_view_height") {
            try db.run("ALTER TABLE settings ADD COLUMN settings_view_height REAL")
        }
        if !existingColumns.contains("settings_view_position") {
            try db.run("ALTER TABLE settings ADD COLUMN settings_view_position TEXT")
        }
    }

    private func migrateSchemaToV3(using db: Connection) throws {
        var hasSettingsViewTab = false
        for row in try db.prepare("PRAGMA table_info(settings)") {
            if let name = row[1] as? String, name == "settings_view_tab" {
                hasSettingsViewTab = true
                break
            }
        }

        guard hasSettingsViewTab else { return }

        let tempSettingsTable = Table("settings_temp_v3")
        try db.run(tempSettingsTable.create { table in
            table.column(settingsId, primaryKey: true)
            table.column(settingsAccent)
            table.column(settingsDebounce)
            table.column(settingsAdvancedDebug)
            table.column(settingsBasicDebug)
            table.column(settingsLanguage)
            table.column(settingsOverlayOpacity)
            table.column(settingsPreviousProfileShortcut)
            table.column(settingsNextProfileShortcut)
            table.column(settingsTileOverlay)
            table.column(settingsUtilityKey)
            table.column(settingsViewHeight)
            table.column(settingsViewPosition)
            table.column(settingsUpdatedAt)
        })

        try db.run(
            """
            INSERT INTO settings_temp_v3 (
                id,
                accent_color_preference,
                debounce_delay,
                is_advanced_debug_enabled,
                is_basic_debug_enabled,
                display_language,
                overlay_opacity,
                profile_manager_shortcut,
                tile_overlay_opacity,
                utility_key,
                settings_view_height,
                settings_view_position,
                updated_at
            )
            SELECT
                id,
                accent_color_preference,
                debounce_delay,
                is_advanced_debug_enabled,
                is_basic_debug_enabled,
                display_language,
                overlay_opacity,
                profile_manager_shortcut,
                tile_overlay_opacity,
                utility_key,
                settings_view_height,
                settings_view_position,
                updated_at
            FROM settings
            """
        )

    try db.run("DROP TABLE settings")
    try db.run("ALTER TABLE settings_temp_v3 RENAME TO settings")
    }

    // v5 migration: rebuild profiles table without accent_color_preference column
    private func migrateSchemaToV5_RemoveProfileAccent(using db: Connection) throws {
        var hasProfileAccent = false
        for row in try db.prepare("PRAGMA table_info(profiles)") {
            if let name = row[1] as? String, name == "accent_color_preference" {
                hasProfileAccent = true
                break
            }
        }
        guard hasProfileAccent else { return }

        let tempProfiles = Table("profiles_temp_v5")
        try db.run(tempProfiles.create { table in
            table.column(profileId, primaryKey: true)
            table.column(profileName)
            table.column(profileOrder)
            table.column(profileIsActive)
            table.column(profileOverlay)
            table.column(profileTileOverlay)
        })

        try db.run(
            """
            INSERT INTO profiles_temp_v5 (
                id,
                name,
                display_order,
                is_active,
                overlay_opacity,
                tile_overlay_opacity
            )
            SELECT
                id,
                name,
                display_order,
                is_active,
                overlay_opacity,
                tile_overlay_opacity
            FROM profiles
            """
        )

        try db.run("DROP TABLE profiles")
        try db.run("ALTER TABLE profiles_temp_v5 RENAME TO profiles")
        try db.run(profilesTable.createIndex(profileIsActive, ifNotExists: true))
    }

    private func migrateSchemaToV6_AddAdvancedDebugActivation(using db: Connection) throws {
        var existingColumns: Set<String> = []
        for row in try db.prepare("PRAGMA table_info(settings)") {
            if let name = row[1] as? String {
                existingColumns.insert(name)
            }
        }
        if !existingColumns.contains("advanced_debug_activated_at") {
            try db.run("ALTER TABLE settings ADD COLUMN advanced_debug_activated_at REAL")
        }
    }

    private func migrateSchemaToV7_AddGeneralShortcut(using db: Connection) throws {
        var existingColumns: Set<String> = []
        for row in try db.prepare("PRAGMA table_info(settings)") {
            if let name = row[1] as? String {
                existingColumns.insert(name)
            }
        }
        if !existingColumns.contains("general_settings_shortcut") {
            try db.run("ALTER TABLE settings ADD COLUMN general_settings_shortcut TEXT")
        }
    }

    private func migrateSchemaToV8_AddOnboardingFlag(using db: Connection) throws {
        var existingColumns: Set<String> = []
        for row in try db.prepare("PRAGMA table_info(settings)") {
            if let name = row[1] as? String {
                existingColumns.insert(name)
            }
        }
        if !existingColumns.contains("suppress_onboarding") {
            try db.run("ALTER TABLE settings ADD COLUMN suppress_onboarding INTEGER NOT NULL DEFAULT 0")
            let defaultValue = DefaultConfiguration.suppressOnboarding ? 1 : 0
            try db.run(settingsTable.update(settingsSuppressOnboarding <- (defaultValue != 0)))
        }
    }

    private func migrateSchemaToV9_AddAnimationsDisabled(using db: Connection) throws {
        var existingColumns: Set<String> = []
        for row in try db.prepare("PRAGMA table_info(settings)") {
            if let name = row[1] as? String {
                existingColumns.insert(name)
            }
        }
        if !existingColumns.contains("animations_disabled") {
            try db.run("ALTER TABLE settings ADD COLUMN animations_disabled INTEGER NOT NULL DEFAULT 0")
            let defaultValue = DefaultConfiguration.animationsDisabled ? 1 : 0
            try db.run(settingsTable.update(settingsAnimationsDisabled <- (defaultValue != 0)))
        }
    }

    private func migrateSchemaToV10_ReplaceProfileShortcuts(using db: Connection) throws {
        var existingColumns: Set<String> = []
        for row in try db.prepare("PRAGMA table_info(settings)") {
            if let name = row[1] as? String {
                existingColumns.insert(name)
            }
        }

        let hasPrevious = existingColumns.contains("previous_profile_shortcut")
        let hasNext = existingColumns.contains("next_profile_shortcut")

        guard !hasPrevious || !hasNext else { return }

        let tempSettings = Table("settings_temp_v10")
        try db.run(tempSettings.create { table in
            table.column(settingsId, primaryKey: true)
            table.column(settingsAccent)
            table.column(settingsDebounce)
            table.column(settingsAdvancedDebug)
            table.column(settingsAdvancedDebugActivatedAt)
            table.column(settingsBasicDebug)
            table.column(settingsLanguage)
            table.column(settingsOverlayOpacity)
            table.column(settingsPreviousProfileShortcut)
            table.column(settingsNextProfileShortcut)
            table.column(settingsTileOverlay)
            table.column(settingsUtilityKey)
            table.column(settingsViewHeight)
            table.column(settingsViewPosition)
            table.column(settingsSuppressOnboarding, defaultValue: DefaultConfiguration.suppressOnboarding)
            table.column(settingsAnimationsDisabled, defaultValue: DefaultConfiguration.animationsDisabled)
            table.column(settingsUpdatedAt)
        })

        try db.run(
            """
            INSERT INTO settings_temp_v10 (
                id,
                accent_color_preference,
                debounce_delay,
                is_advanced_debug_enabled,
                advanced_debug_activated_at,
                is_basic_debug_enabled,
                display_language,
                overlay_opacity,
                previous_profile_shortcut,
                next_profile_shortcut,
                tile_overlay_opacity,
                utility_key,
                settings_view_height,
                settings_view_position,
                suppress_onboarding,
                animations_disabled,
                updated_at
            )
            SELECT
                id,
                accent_color_preference,
                debounce_delay,
                is_advanced_debug_enabled,
                advanced_debug_activated_at,
                is_basic_debug_enabled,
                display_language,
                overlay_opacity,
                general_settings_shortcut,
                profile_manager_shortcut,
                tile_overlay_opacity,
                utility_key,
                settings_view_height,
                settings_view_position,
                suppress_onboarding,
                animations_disabled,
                updated_at
            FROM settings
            """
        )

        try db.run("DROP TABLE settings")
        try db.run("ALTER TABLE settings_temp_v10 RENAME TO settings")
    }

    private func migrateSchemaToV11_AddProfilePreferenceOverrides(using db: Connection) throws {
        var existingColumns: Set<String> = []
        for row in try db.prepare("PRAGMA table_info(profiles)") {
            if let name = row[1] as? String {
                existingColumns.insert(name)
            }
        }
        if !existingColumns.contains("utility_key_override") {
            try db.run("ALTER TABLE profiles ADD COLUMN utility_key_override TEXT")
        }
        if !existingColumns.contains("accent_color_override") {
            try db.run("ALTER TABLE profiles ADD COLUMN accent_color_override TEXT")
        }
    }

    private func migrateSchemaToV12_AddDeactivationKey(using db: Connection) throws {
        var existingColumns: Set<String> = []
        for row in try db.prepare("PRAGMA table_info(settings)") {
            if let name = row[1] as? String {
                existingColumns.insert(name)
            }
        }
        if !existingColumns.contains("deactivation_key") {
            try db.run("ALTER TABLE settings ADD COLUMN deactivation_key TEXT")
        }
    }

    /// Remove all existing profiles as they may contain global coordinates. This is a one-time cleanup.
    private func invalidateLegacyProfiles(using db: Connection) throws {
        try db.transaction {
            try db.run(tilesTable.delete())
            try db.run(monitorsTable.delete())
            try db.run(profilesTable.delete())
        }
        recordDebugEvent(source: "DatabaseService", message: "Legacy profiles invalidated (coordinate system change)", group: "Migration")
        NotificationCenter.default.post(name: .databaseProfilesDidChange, object: nil)
    }

    private func insertSettings(_ settings: AppSettings, using db: Connection) throws {
        try db.run(settingsTable.insert(or: .replace,
                                        settingsId <- 1,
                                        settingsAccent <- settings.accentColorPreference.rawValue,
                                        settingsDebounce <- settings.debounceDelay,
                                        settingsAdvancedDebug <- settings.isAdvancedDebugEnabled,
                                        settingsAdvancedDebugActivatedAt <- settings.advancedDebugActivationDate?.timeIntervalSince1970,
                                        settingsBasicDebug <- settings.isBasicDebugEnabled,
                                        settingsLanguage <- settings.displayLanguage.rawValue,
                                        settingsOverlayOpacity <- settings.overlayOpacity,
                                        settingsPreviousProfileShortcut <- encodeShortcut(settings.previousProfileShortcut),
                                        settingsNextProfileShortcut <- encodeShortcut(settings.nextProfileShortcut),
                                        settingsTileOverlay <- settings.tileOverlayOpacity,
                                        settingsUtilityKey <- settings.utilityKey.rawValue,
                                        settingsDeactivationKey <- settings.deactivationKey?.rawValue,
                                        settingsViewHeight <- settings.settingsViewHeight,
                                        settingsViewPosition <- encodeSettingsWindowPosition(settings.settingsViewPosition),
                                        settingsSuppressOnboarding <- settings.suppressOnboarding,
                                        settingsAnimationsDisabled <- settings.animationsDisabled,
                                        settingsUpdatedAt <- Date()))
    }

    private func persistMonitors(_ monitors: [Monitor], forProfile profileId: UUID, using db: Connection) throws {
        for monitor in monitors {
            try db.run(monitorsTable.insert(
                monitorId <- monitor.id.uuidString,
                monitorProfileId <- profileId.uuidString,
                monitorDevice <- monitor.device,
                monitorWidth <- monitor.totalWidth,
                monitorHeight <- monitor.totalHeight,
                monitorFrameX <- monitor.frameX,
                monitorFrameY <- monitor.frameY,
                monitorConnected <- monitor.isConnected
            ))
            for tile in monitor.tiles {
                try db.run(tilesTable.insert(
                    tileId <- tile.id.uuidString,
                    tileMonitorId <- monitor.id.uuidString,
                    tileStartX <- tile.startX,
                    tileStartY <- tile.startY,
                    tileEndX <- tile.endX,
                    tileEndY <- tile.endY,
                    tileZIndex <- tile.zIndex,
                    tileSize <- tile.size
                ))
            }
        }
    }

    private func deleteMonitors(forProfileId id: UUID, using db: Connection) throws {
        let monitorRows = monitorsTable.filter(monitorProfileId == id.uuidString)
        for row in try db.prepare(monitorRows) {
            let monId = row[monitorId]
            let tilesRows = tilesTable.filter(tileMonitorId == monId)
            try db.run(tilesRows.delete())
        }
        try db.run(monitorRows.delete())
    }

    private func decodeSettings(from row: Row) throws -> AppSettings {
        var settings = AppSettings()
        settings.accentColorPreference = AccentColorPreference(rawValue: row[settingsAccent]) ?? DefaultConfiguration.accentColorPreference
        settings.debounceDelay = min(max(row[settingsDebounce], 0.0), 1.0)
        settings.isAdvancedDebugEnabled = row[settingsAdvancedDebug]
        if let activationTimestamp = row[settingsAdvancedDebugActivatedAt] {
            settings.advancedDebugActivationDate = Date(timeIntervalSince1970: activationTimestamp)
        }
        settings.isBasicDebugEnabled = row[settingsBasicDebug]
        settings.displayLanguage = Language(rawValue: row[settingsLanguage]) ?? DefaultConfiguration.language
        settings.overlayOpacity = row[settingsOverlayOpacity]
        settings.previousProfileShortcut = try decodeShortcut(row[settingsPreviousProfileShortcut])
        settings.nextProfileShortcut = try decodeShortcut(row[settingsNextProfileShortcut])
        settings.tileOverlayOpacity = row[settingsTileOverlay]
    settings.utilityKey = UtilityKey.fromPersistedString(row[settingsUtilityKey]) ?? DefaultConfiguration.utilityKey
            settings.deactivationKey = UtilityKey.fromPersistedString(row[settingsDeactivationKey])
        settings.settingsViewHeight = row[settingsViewHeight]
        settings.settingsViewPosition = try decodeSettingsWindowPosition(row[settingsViewPosition])
        settings.suppressOnboarding = row[settingsSuppressOnboarding]
        settings.animationsDisabled = (try? row.get(settingsAnimationsDisabled)) ?? DefaultConfiguration.animationsDisabled
        return settings
    }

    private func encodeShortcut(_ shortcut: KeyboardShortcut?) -> String? {
        guard let shortcut else { return nil }
        guard let data = try? JSONEncoder().encode(shortcut) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func decodeShortcut(_ value: String?) throws -> KeyboardShortcut? {
        guard let value, let data = value.data(using: .utf8) else { return nil }
        return try JSONDecoder().decode(KeyboardShortcut.self, from: data)
    }

    private func encodeSettingsWindowPosition(_ position: SettingsWindowPosition?) -> String? {
        guard let position else { return nil }
        guard let data = try? JSONEncoder().encode(position) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func decodeSettingsWindowPosition(_ value: String?) throws -> SettingsWindowPosition? {
        guard let value, let data = value.data(using: .utf8) else { return nil }
        return try JSONDecoder().decode(SettingsWindowPosition.self, from: data)
    }

    private static func migrateLegacyDatabaseIfNeeded(bundleIdentifier: String, fileManager: FileManager, to newURL: URL) {
        guard let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let legacyDirectory = documentsURL.appendingPathComponent(bundleIdentifier, isDirectory: true)
        let legacyDatabaseURL = legacyDirectory.appendingPathComponent("tileswm.sqlite3")
        guard fileManager.fileExists(atPath: legacyDatabaseURL.path) else { return }

        do {
            if !fileManager.fileExists(atPath: newURL.path) {
                try fileManager.moveItem(at: legacyDatabaseURL, to: newURL)
            }
            try? fileManager.setAttributes([
                .posixPermissions: NSNumber(value: 0o600)
            ], ofItemAtPath: newURL.path)

            let suffixes = ["-wal", "-shm"]
            for suffix in suffixes {
                let legacyFile = URL(fileURLWithPath: legacyDatabaseURL.path + suffix)
                let newFile = URL(fileURLWithPath: newURL.path + suffix)
                guard fileManager.fileExists(atPath: legacyFile.path) else { continue }
                if fileManager.fileExists(atPath: newFile.path) {
                    try? fileManager.removeItem(at: legacyFile)
                } else {
                    try fileManager.moveItem(at: legacyFile, to: newFile)
                }
                try? fileManager.setAttributes([
                    .posixPermissions: NSNumber(value: 0o600)
                ], ofItemAtPath: newFile.path)
            }

            if let contents = try? fileManager.contentsOfDirectory(atPath: legacyDirectory.path), contents.isEmpty {
                try? fileManager.removeItem(at: legacyDirectory)
            }
        } catch {
            // Ignore migration failures; new database will be created instead.
        }
    }

    private func logJournalModeIfFallback(reason: String) {
        guard pool.journalMode.lowercased() != "wal" else { return }
        recordDebugEvent(
            source: "DatabaseService",
            message: "Journal mode fallback to \(pool.journalMode.uppercased()) while \(reason)",
            group: "Lifecycle"
        )
    }

    private func recordDebugEvent(source: String, message: String, group: String) {
        guard shouldRecordDebugMessages() else { return }
        let debugMessage = DebugMessage(
            session: debugSessionIdentifier,
            source: source,
            message: message,
            group: group,
            date: Date()
        )
        insertDebugMessage(debugMessage)
    }

    private func secureDeleteFile(at url: URL) throws {
        guard fileManager.fileExists(atPath: url.path) else { return }
        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        guard let fileSize = attributes[.size] as? NSNumber else {
            throw DatabaseServiceError.secureDeleteFailed
        }
        guard let handle = try? FileHandle(forWritingTo: url) else {
            throw DatabaseServiceError.secureDeleteFailed
        }
        defer { try? handle.close() }

        let bufferSize = 4096
        var remaining = fileSize.intValue
        var randomBytes = [UInt8](repeating: 0, count: bufferSize)

        while remaining > 0 {
            let chunk = min(bufferSize, remaining)
            let status = SecRandomCopyBytes(kSecRandomDefault, chunk, &randomBytes)
            if status != errSecSuccess {
                throw DatabaseServiceError.secureDeleteFailed
            }
            handle.write(Data(randomBytes[0..<chunk]))
            remaining -= chunk
        }
        try handle.synchronize()
        try fileManager.removeItem(at: url)

        let walURL = URL(fileURLWithPath: url.path + "-wal")
        let shmURL = URL(fileURLWithPath: url.path + "-shm")
        if fileManager.fileExists(atPath: walURL.path) {
            try fileManager.removeItem(at: walURL)
        }
        if fileManager.fileExists(atPath: shmURL.path) {
            try fileManager.removeItem(at: shmURL)
        }
    }

    private func recoverFromCorruption() throws {
        readerQueue.sync { }
        writerQueue.sync {
            pool.closeAll()
        }
        try secureDeleteFile(at: databaseURL)
        pool = try ConnectionPool(path: databaseURL.path)
        try applyMigrationsIfNeeded()
        logJournalModeIfFallback(reason: "recovering from corruption")
        recordDebugEvent(source: "DatabaseService", message: "Database corruption detected and recovered", group: "Recovery")
    }
}

// MARK: - Connection Pool
private final class ConnectionPool {
    private let poolQueue = DispatchQueue(label: "dev.steinhorst.tileswm.db.pool", attributes: .concurrent)
    private var readers: [Connection] = []
    private let semaphore: DispatchSemaphore
    private let path: String
    private let poolSize: Int
    private var writerConnection: Connection?
    let journalMode: String

    init(path: String, poolSize: Int = 2) throws {
        self.path = path
        self.poolSize = max(1, poolSize)

        let writer = try Connection(path, readonly: false)
        writer.busyTimeout = 5.0
        try writer.execute("PRAGMA foreign_keys = ON")

        var resolvedJournalMode = "unknown"
        do {
            if let result = try writer.scalar("PRAGMA journal_mode = WAL") as? String {
                resolvedJournalMode = result.lowercased()
            }
        } catch {
            if let existingMode = try? writer.scalar("PRAGMA journal_mode") as? String {
                resolvedJournalMode = existingMode.lowercased()
            }
        }

        if resolvedJournalMode.isEmpty || resolvedJournalMode == "unknown" {
            resolvedJournalMode = "delete"
        }

        journalMode = resolvedJournalMode

        writerConnection = writer
        semaphore = DispatchSemaphore(value: self.poolSize)

        for _ in 0..<self.poolSize {
            let reader = try Connection(path, readonly: true)
            reader.busyTimeout = 5.0
            try reader.execute("PRAGMA foreign_keys = ON")
            readers.append(reader)
        }
    }

    @discardableResult
    func withWriter<T>(_ block: (Connection) throws -> T) throws -> T {
        guard let writer = writerConnection else {
            throw DatabaseServiceError.invalidDatabasePath
        }
        return try block(writer)
    }

    func withReader<T>(_ block: (Connection) throws -> T) throws -> T {
        semaphore.wait()
        var connection: Connection!
        poolQueue.sync(flags: .barrier) {
            if self.readers.isEmpty {
                connection = try? Connection(path, readonly: true)
                connection?.busyTimeout = 5.0
                try? connection?.execute("PRAGMA foreign_keys = ON")
            } else {
                connection = self.readers.removeLast()
            }
        }

        guard let activeConnection = connection else {
            semaphore.signal()
            throw DatabaseServiceError.invalidDatabasePath
        }

        defer {
            poolQueue.async(flags: .barrier) {
                self.readers.append(activeConnection)
            }
            semaphore.signal()
        }
        return try block(activeConnection)
    }

    func closeAll() {
        poolQueue.sync(flags: .barrier) {
            self.readers.removeAll()
            self.writerConnection = nil
        }
    }
}
