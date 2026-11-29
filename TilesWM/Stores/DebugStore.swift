// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import SwiftUI

final class DebugStore: ObservableObject {
    @Published private(set) var messages: [DebugMessage] = []
    @Published private(set) var messageSources: [String] = []

    static let shared = DebugStore()

    // Use a constant identifier as the tag value, not the localized string
    static let allMessagesSourceTag = "__ALL_MESSAGES__"

    // Computed property for display purposes only
    static var allMessagesSourceDisplay: String {
        LocalizationService.shared.string("debug.all_messages")
    }

    var isDebugEnabled: Bool = false

    private let database = DatabaseService.shared
    private let sessionIdentifier = UUID().uuidString
    private var liveObserver: NSObjectProtocol?
    private let workerQueue = DispatchQueue(label: "dev.steinhorst.tileswm.debugStore", qos: .userInitiated)
    private var isLiveReaderActive = false
    private let liveMessageLimit = 2000
    private var uniqueSources = Set<String>()

    private init() {
        // Initialize messageSources as empty to avoid circular dependency
        // It will be populated when first accessed after LocalizationService is ready
    }

    /// Initialize the message sources after LocalizationService is ready
    /// This should be called after app initialization is complete
    func initializeMessageSources() {
        if messageSources.isEmpty {
            messageSources = [Self.allMessagesSourceTag]
        }
    }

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
            resetMessagesOnMainThread()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.resetMessagesOnMainThread()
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
            if Thread.isMainThread {
                resetMessagesOnMainThread()
            } else {
                DispatchQueue.main.async { [weak self] in
                    self?.resetMessagesOnMainThread()
                }
            }
            return
        }
        guard !isLiveReaderActive else { return }
        isLiveReaderActive = true

        workerQueue.async { [weak self] in
            guard let self else { return }
            let fetched = self.database.fetchDebugMessages(limit: self.liveMessageLimit, newestFirst: true)
            DispatchQueue.main.async {
                self.replaceMessagesOnMainThread(with: fetched)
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
                self.appendMessageOnMainThread(message)
            } else {
                self.workerQueue.async { [weak self] in
                    guard let self else { return }
                    let fetched = self.database.fetchDebugMessages(limit: self.liveMessageLimit, newestFirst: true)
                    DispatchQueue.main.async {
                        self.replaceMessagesOnMainThread(with: fetched)
                    }
                }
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

// MARK: - Private Helpers

private extension DebugStore {
    func replaceMessagesOnMainThread(with newMessages: [DebugMessage]) {
        assert(Thread.isMainThread)
        let trimmed: [DebugMessage]
        if newMessages.count > liveMessageLimit {
            trimmed = Array(newMessages.suffix(liveMessageLimit))
        } else {
            trimmed = newMessages
        }
        messages = trimmed
        uniqueSources = Set(trimmed.map { $0.source })
        messageSources = [Self.allMessagesSourceTag] + uniqueSources.sorted()
    }

    func resetMessagesOnMainThread() {
        replaceMessagesOnMainThread(with: [])
    }

    func appendMessageOnMainThread(_ message: DebugMessage) {
        assert(Thread.isMainThread)
        messages.append(message)
        var needsRebuild = uniqueSources.insert(message.source).inserted
        if messages.count > liveMessageLimit {
            let overflow = messages.count - liveMessageLimit
            messages.removeFirst(overflow)
            needsRebuild = true
        }
        if needsRebuild {
            uniqueSources = Set(messages.map { $0.source })
            messageSources = [Self.allMessagesSourceTag] + uniqueSources.sorted()
        }
    }
}
