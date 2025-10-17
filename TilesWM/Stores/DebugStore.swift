import Foundation
import SwiftUI

final class DebugStore: ObservableObject {
    @Published private(set) var messages: [DebugMessage] = []

    static let shared = DebugStore()

    var isDebugEnabled: Bool = false

    private let database = DatabaseService.shared
    private let sessionIdentifier = UUID().uuidString
    private var liveObserver: NSObjectProtocol?
    private let workerQueue = DispatchQueue(label: "dev.steinhorst.tileswm.debugStore", qos: .userInitiated)
    private var isLiveReaderActive = false

    private init() {}

    // MARK: - Message Management

    func addMessage(source: String, message: String, group: String) {
        guard isDebugEnabled else { return }
        let debugMessage = DebugMessage(
            session: sessionIdentifier,
            source: source,
            message: message,
            group: group,
            date: Date()
        )
        database.insertDebugMessage(debugMessage)
    }

    func clearAllMessages() {
        if Thread.isMainThread {
            messages.removeAll()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.messages.removeAll()
            }
        }
        database.purgeDebugMessages()
    }

    /// Returns every debug message persisted for the current run. Used when exporting logs.
    func exportableMessages() -> [DebugMessage] {
        guard isDebugEnabled else { return [] }
        return database.fetchDebugMessages()
    }

    // MARK: - Live Reader Management

    func startLiveReader() {
        guard isDebugEnabled else {
            messages = []
            return
        }
        guard !isLiveReaderActive else { return }
        isLiveReaderActive = true

        workerQueue.async { [weak self] in
            guard let self else { return }
            let fetched = self.database.fetchDebugMessages()
            DispatchQueue.main.async {
                self.messages = fetched
            }
        }

        liveObserver = NotificationCenter.default.addObserver(
            forName: .databaseDebugMessageInserted,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            guard self.isDebugEnabled else { return }
            if let message = notification.object as? DebugMessage {
                self.messages.append(message)
            } else {
                self.messages = self.database.fetchDebugMessages()
            }
        }
    }

    func stopLiveReader() {
        guard isLiveReaderActive else { return }
        isLiveReaderActive = false
        if let observer = liveObserver {
            NotificationCenter.default.removeObserver(observer)
            liveObserver = nil
        }
    }
}
