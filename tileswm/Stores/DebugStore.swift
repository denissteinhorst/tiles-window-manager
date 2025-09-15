import Foundation
import SwiftUI

class DebugStore: ObservableObject {
    @Published private(set) var messages: [DebugMessage] = []
    private let fileManager = FileManager.default
    private let messagesURL: URL
    private let currentSession: String

    // Add a flag that can be controlled externally
    var isDebugEnabled: Bool = false

    static let shared = DebugStore()

    private init() {
        self.currentSession = UUID().uuidString
        let applicationSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.tileswm"
        let appFolder = applicationSupport.appendingPathComponent(bundleIdentifier)
        messagesURL = appFolder.appendingPathComponent("debug_messages.json")

        // Create directory if needed
        try? fileManager.createDirectory(at: appFolder, withIntermediateDirectories: true)

        // Load existing messages
        loadMessages()

        // Add session boundary
        clearAllMessages()
    }

    private func loadMessages() {
        guard fileManager.fileExists(atPath: messagesURL.path) else { return }

        do {
            let data = try Data(contentsOf: messagesURL)
            messages = try JSONDecoder().decode([DebugMessage].self, from: data)
        } catch {
            NSLog("Failed to load debug messages: \(error)")
        }
    }

    private func saveMessages() {
        // Use our local flag instead of direct GlobalStore reference
        if !isDebugEnabled {
            return
        }

        do {
            let data = try JSONEncoder().encode(messages)
            try data.write(to: messagesURL)
        } catch {
            NSLog("Failed to save debug messages: \(error)")
        }
    }

    func addMessage(source: String, message: String, group: String) {
        // Only add messages if debug is enabled
        if !isDebugEnabled {
            return
        }

        let newMessage = DebugMessage(
            session: currentSession,
            source: source,
            message: message,
            group: group,
            date: Date()
        )
        messages.append(newMessage)
        saveMessages()
        objectWillChange.send()
    }

    func clearAllMessages() {
        messages.removeAll()
        saveMessages()
        // Always send objectWillChange for clearAllMessages since this should update the UI
        objectWillChange.send()
    }
}
