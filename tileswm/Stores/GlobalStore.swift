import Foundation
import SwiftUI

class GlobalStore: ObservableObject {
    @Published private(set) var global: Global
    @Published var showError = false
    private let fileManager = FileManager.default
    private let globalURL: URL
    private let debugStore: DebugStore

    static let shared = GlobalStore()

    var debounceDelay: Double {
        get { global.debounceDelay }
        set {
            let boundedValue = min(max(newValue, 0.0), 1.0)
            if global.debounceDelay != boundedValue {
                updateGlobal { $0.debounceDelay = boundedValue }
                // Logging is optional here
            }
        }
    }

    private init() {
        let applicationSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.tileswm"
        let appFolder = applicationSupport.appendingPathComponent(bundleIdentifier)
        globalURL = appFolder.appendingPathComponent("global.json")

        // Initialize with default values first
        let initialGlobal = Global()
        self.global = initialGlobal
        self.debugStore = DebugStore.shared

        // Create directory if needed
        try? fileManager.createDirectory(at: appFolder, withIntermediateDirectories: true)

        // Then load saved state
        if let loadedGlobal = loadGlobal() {
            self.global = loadedGlobal
        }

        // Sync debug state after initialization
    debugStore.isDebugEnabled = global.isAdvancedDebugEnabled
    }

    // MARK: - Basic CRUD Operations

    private func loadGlobal() -> Global? {
        guard fileManager.fileExists(atPath: globalURL.path) else {
            self.debugStore.addMessage(
                source: "GlobalStore",
                message: "No existing global state found, using defaults",
                group: "Informal"
            )
            return nil
        }

        do {
            let data = try Data(contentsOf: globalURL)

            // Try to decode with the current model
            if let decodedGlobal = try? JSONDecoder().decode(Global.self, from: data) {
                return decodedGlobal
            }

            // If decoding fails, delete the corrupted file
            try fileManager.removeItem(at: globalURL)
            self.debugStore.addMessage(
                source: "GlobalStore",
                message: "Removed corrupted global state file",
                group: "Cleanup"
            )

        } catch {
            self.debugStore.addMessage(
                source: "GlobalStore",
                message: "Failed to read global state: \(error)",
                group: "Error"
            )
        }
        return nil
    }

    func reloadGlobal() {
        if let loadedGlobal = loadGlobal() {
            global = loadedGlobal
        }
    }

    func saveGlobal() throws {
        let encodedData = try JSONEncoder().encode(global)
        try encodedData.write(to: globalURL)
    }

    // MARK: - State Management

    func updateGlobal(_ updater: @escaping (inout Global) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            var updated = self.global
            updater(&updated)
            self.global = updated
            try? self.saveGlobal()
            self.objectWillChange.send()
        }
    }

    // MARK: - Individual Property Updates

    func updateDebugState(_ isAdvanced: Bool) {
        global.isAdvancedDebugEnabled = isAdvanced
        // Update the debug store flag when the debug state changes
        debugStore.isDebugEnabled = isAdvanced

        // Only log if debugging is being enabled, not disabled
        if isAdvanced {
            self.debugStore.addMessage(
                source: "GlobalStore",
                message: "Debug mode enabled",
                group: "Informal"
            )
        } else {
            // Clear all debug messages when debug is disabled
            self.debugStore.clearAllMessages()
        }

        objectWillChange.send()

        // Save after state update
        try? saveGlobal()
    }

    // Controls visibility of Debug tab. When disabled, also ensure advanced debug gets turned off.
    func updateBasicDebugEnabled(_ enabled: Bool) {
        if global.isBasicDebugEnabled == enabled { return }
        updateGlobal { g in
            g.isBasicDebugEnabled = enabled
            if !enabled && g.isAdvancedDebugEnabled {
                g.isAdvancedDebugEnabled = false
                self.debugStore.isDebugEnabled = false
                self.debugStore.clearAllMessages()
            }
        }
        if enabled {
            self.debugStore.addMessage(
                source: "GlobalStore",
                message: "Basic debugging mode enabled",
                group: "Informal"
            )
        }
    }

    func updateCurrentMonitor() {
        if let currentMonitor = getCurrentMonitor() {
            updateGlobal { global in
                global.currentMonitorName = currentMonitor.device
            }
        }
    }

    // Start monitoring cursor position
    private var cursorMonitoringTimer: Timer?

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

    func updateActiveWindowData(_ reference: String?, pid: pid_t? = nil) {
        updateGlobal { global in
            global.activeWindowTitle = reference
            global.activeWindowPid = pid.map { String($0) }
        }
    }

    func updateDraggingState(_ isDragging: Bool) {
        // Only update if there's an actual change to avoid unnecessary updates
        if global.isDragging != isDragging {
            updateGlobal { global in
                global.isDragging = isDragging
            }

            // Log state changes for debugging
            if isDragging {
                debugStore.addMessage(
                    source: "GlobalStore",
                    message: "Dragging state updated to TRUE",
                    group: "Debug"
                )
            } else {
                debugStore.addMessage(
                    source: "GlobalStore",
                    message: "Dragging state updated to FALSE",
                    group: "Debug"
                )
            }
        }
    }

    // Method to update the utility key
    func updateUtilityKey(_ key: UtilityKey) {
        updateGlobal { global in
            global.utilityKey = key
        }

        self.debugStore.addMessage(
            source: "GlobalStore",
            message: "Utility key updated to: \(key.displayName)",
            group: "Informal"
        )
    }

    func updateUtilityKeyPressed(_ isPressed: Bool) {
        updateGlobal { global in
            global.isUtilityKeyPressed = isPressed
        }
    }

    func updateAccessibilityPermission(_ hasPermission: Bool) {
        if global.hasAccessibilityPerm != hasPermission {
            updateGlobal { global in
                global.hasAccessibilityPerm = hasPermission
            }
        }
    }

    func updateMouseDownState(_ isMouseDown: Bool) {
        updateGlobal { global in
            global.isMouseDown = isMouseDown
        }
    }

    // Rename method to match Swift naming conventions
    func updateDebounceDelay(_ seconds: Double) {
            // Use the property setter to update the delay,
            // this ensures _debounceDelay is updated as well.
            self.debounceDelay = seconds

        debugStore.addMessage(
            source: "GlobalStore",
            message: "Debounce delay updated to: \(String(format: "%.2f", seconds)) seconds",
            group: "Settings"
        )
    }

    func updateActiveProfile(_ profileId: String?) {
        DispatchQueue.main.async { [weak self] in
            self?.updateGlobal { global in
                global.currentActiveProfile = profileId
            }

            self?.debugStore.addMessage(
                source: "GlobalStore",
                message: "Active profile updated to: \(profileId ?? "none")",
                group: "Informal"
            )
        }
    }

    // MARK: - Profile Manager Shortcut
    func updateProfileManagerShortcut(_ shortcut: ProfileManagerShortcut?) {
        updateGlobal { global in
            global.profileManagerShortcut = shortcut
        }
        if let shortcut = shortcut {
            debugStore.addMessage(
                source: "GlobalStore",
                message: "Profile manager shortcut set to: \(shortcut.displayString)",
                group: "Settings"
            )
        } else {
            debugStore.addMessage(
                source: "GlobalStore",
                message: "Profile manager shortcut cleared",
                group: "Settings"
            )
        }
    }

    // MARK: - Language
    func updateLanguage(_ language: Language) {
        updateGlobal { global in
            global.language = language
        }
        debugStore.addMessage(
            source: "GlobalStore",
            message: "Language updated to: \(language.displayName)",
            group: "Settings"
        )
    }
}
