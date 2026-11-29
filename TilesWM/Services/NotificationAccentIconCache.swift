// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import AppKit

/// Caches generated accent color notification icons on disk next to the database so they can be reused
/// without recreating the bitmap for every notification delivery.
final class NotificationAccentIconCache {
    static let shared = NotificationAccentIconCache()

    private let fileManager = FileManager.default
    private let debugStore = DebugStore.shared
    private let cacheDirectory: URL
    private let temporaryDirectory: URL
    private let queue = DispatchQueue(label: "dev.steinhorst.tileswm.notificationAccentIconCache")
    private var memoryCache: [String: URL] = [:]

    private init() {
        let databaseDirectory = DatabaseService.shared.databaseURL.deletingLastPathComponent()
        cacheDirectory = databaseDirectory.appendingPathComponent("notification-icons", isDirectory: true)
        temporaryDirectory = fileManager.temporaryDirectory.appendingPathComponent("dev.steinhorst.tileswm.notifications", isDirectory: true)

        queue.sync {
            if !fileManager.fileExists(atPath: cacheDirectory.path) {
                do {
                    try fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
                    debugStore.addMessage(
                        source: "NotificationAccentIconCache",
                        message: "Created notification icon cache directory at \(cacheDirectory.path)",
                        group: "Lifecycle"
                    )
                } catch {
                    debugStore.addMessage(
                        source: "NotificationAccentIconCache",
                        message: "Failed to create cache directory: \(error.localizedDescription)",
                        group: "Error"
                    )
                }
            }

            try? fileManager.setAttributes([.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: cacheDirectory.path)
            var resourceValues = URLResourceValues()
            resourceValues.isExcludedFromBackup = true
            var cacheURL = cacheDirectory
            try? cacheURL.setResourceValues(resourceValues)

            if !fileManager.fileExists(atPath: temporaryDirectory.path) {
                try? fileManager.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
            }
        }
    }

    /// Returns the cached icon URL for the given preference, generating and persisting it when missing.
    /// - Parameter preference: Accent color preference (must not be `.system`).
    /// - Returns: File URL pointing to the cached PNG or nil if generation or persistence failed.
    func iconURL(for preference: AccentColorPreference) -> URL? {
        guard preference != .system else { return nil }

        return queue.sync {
            let key = preference.rawValue
            if let cached = memoryCache[key], fileManager.fileExists(atPath: cached.path) {
                return cached
            }

            let fileURL = cacheDirectory.appendingPathComponent("accent-\(key).png", isDirectory: false)
            if fileManager.fileExists(atPath: fileURL.path) {
                memoryCache[key] = fileURL
                return fileURL
            }

            guard let data = createAccentColorNotificationIcon(color: preference.nsColor, size: 64) else {
                debugStore.addMessage(
                    source: "NotificationAccentIconCache",
                    message: "Failed to generate icon data for preference \(preference.rawValue)",
                    group: "Error"
                )
                return nil
            }

            do {
                try data.write(to: fileURL, options: .atomic)
                try? fileManager.setAttributes([.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: fileURL.path)
                memoryCache[key] = fileURL
                debugStore.addMessage(
                    source: "NotificationAccentIconCache",
                    message: "Cached notification icon for preference \(preference.rawValue) at \(fileURL.lastPathComponent)",
                    group: "Informal"
                )
                return fileURL
            } catch {
                debugStore.addMessage(
                    source: "NotificationAccentIconCache",
                    message: "Failed to persist icon data for \(preference.rawValue): \(error.localizedDescription)",
                    group: "Error"
                )
                return nil
            }
        }
    }

    /// Clears both the in-memory and on-disk cache. Mainly used for debugging.
    func clearCache() {
        queue.sync {
            memoryCache.removeAll()
            if fileManager.fileExists(atPath: cacheDirectory.path) {
                do {
                    let contents = try fileManager.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: nil)
                    for url in contents {
                        try? fileManager.removeItem(at: url)
                    }
                } catch {
                    // Ignore cleanup failures
                }
            }
            if fileManager.fileExists(atPath: temporaryDirectory.path) {
                try? fileManager.removeItem(at: temporaryDirectory)
                try? fileManager.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
            }
        }
    }

    /// Generates and stores icons for all predefined accent colors asynchronously.
    func prewarmCache() {
        let preferences = AccentColorPreference.allCases.filter { $0 != .system }
        DispatchQueue.global(qos: .utility).async {
            preferences.forEach { _ = self.iconURL(for: $0) }
        }
    }

    /// Provides a dedicated copy of the cached icon suitable for use as a notification attachment.
    /// The system may move the attachment file, so we copy it into a temporary workspace.
    func attachmentURL(for preference: AccentColorPreference) -> URL? {
        guard let sourceURL = iconURL(for: preference) else { return nil }

        return queue.sync {
            let destination = temporaryDirectory.appendingPathComponent("accent-\(preference.rawValue)-\(UUID().uuidString).png")
            do {
                if fileManager.fileExists(atPath: destination.path) {
                    try fileManager.removeItem(at: destination)
                }
                try fileManager.copyItem(at: sourceURL, to: destination)
                try? fileManager.setAttributes([.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: destination.path)
                return destination
            } catch {
                debugStore.addMessage(
                    source: "NotificationAccentIconCache",
                    message: "Failed to prepare attachment copy for \(preference.rawValue): \(error.localizedDescription)",
                    group: "Error"
                )
                return nil
            }
        }
    }
}
