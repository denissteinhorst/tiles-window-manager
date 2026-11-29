// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import Combine
import AppKit
import ServiceManagement

/// Manages registration of TilesWM as a login item via `SMAppService` so the
/// main application shows up in the user's Login Items list.
final class AutostartService {
    static let shared = AutostartService()

    enum State: Equatable {
        case unknown
        case enabled
        case disabled
        case requiresApproval
        case unavailable
    }

    enum AutostartError: LocalizedError {
        case unsupported
        case registrationFailed(Error)
        case removalFailed(Error)

        var errorDescription: String? {
            switch self {
            case .unsupported:
                return "Automatic launch requires macOS 13 or later."
            case .registrationFailed(let error):
                return "Failed to register TilesWM for autostart: \(error.localizedDescription)"
            case .removalFailed(let error):
                return "Failed to remove TilesWM from autostart: \(error.localizedDescription)"
            }
        }
    }

    private let debugStore = DebugStore.shared
    private let stateSubject = CurrentValueSubject<State, Never>(.unknown)
    private let workerQueue = DispatchQueue(label: "dev.steinhorst.tileswm.autostart", qos: .utility)

    var state: State { stateSubject.value }
    var statePublisher: AnyPublisher<State, Never> { stateSubject.eraseToAnyPublisher() }

    private init() {
        refreshStatus()
    }

    func refreshStatus() {
        guard #available(macOS 13.0, *) else {
            stateSubject.send(.unavailable)
            return
        }
        workerQueue.async { [weak self] in
            guard let self else { return }
            let mapped = self.map(status: SMAppService.mainApp.status)
            DispatchQueue.main.async {
                self.stateSubject.send(mapped)
            }
        }
    }

    func enableAutostart(completion: ((Result<State, Error>) -> Void)? = nil) {
        guard #available(macOS 13.0, *) else {
            stateSubject.send(.unavailable)
            completion?(.failure(AutostartError.unsupported))
            return
        }
        workerQueue.async { [weak self] in
            guard let self else { return }
            do {
                try SMAppService.mainApp.register()
                let mapped = self.map(status: SMAppService.mainApp.status)
                DispatchQueue.main.async {
                    self.stateSubject.send(mapped)
                    completion?(.success(mapped))
                }
            } catch {
                self.debugStore.addMessage(
                    source: "AutostartService",
                    message: "Failed to enable autostart: \(error.localizedDescription)",
                    group: "Error"
                )
                DispatchQueue.main.async {
                    self.stateSubject.send(.disabled)
                    completion?(.failure(AutostartError.registrationFailed(error)))
                }
            }
        }
    }

    func disableAutostart(completion: ((Result<State, Error>) -> Void)? = nil) {
        guard #available(macOS 13.0, *) else {
            stateSubject.send(.unavailable)
            completion?(.failure(AutostartError.unsupported))
            return
        }
        workerQueue.async { [weak self] in
            guard let self else { return }
            do {
                try SMAppService.mainApp.unregister()
                let mapped = self.map(status: SMAppService.mainApp.status)
                DispatchQueue.main.async {
                    self.stateSubject.send(mapped)
                    completion?(.success(mapped))
                }
            } catch {
                self.debugStore.addMessage(
                    source: "AutostartService",
                    message: "Failed to disable autostart: \(error.localizedDescription)",
                    group: "Error"
                )
                DispatchQueue.main.async {
                    completion?(.failure(AutostartError.removalFailed(error)))
                }
            }
        }
    }

    func openLoginItemsSettings() {
        let urls = [
            URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"),
            URL(string: "x-apple.systempreferences:com.apple.preference.users?LoginItems")
        ].compactMap { $0 }

        guard let openedURL = urls.first(where: { NSWorkspace.shared.open($0) }) else {
            debugStore.addMessage(
                source: "AutostartService",
                message: "Failed to open Login Items settings pane",
                group: "Error"
            )
            return
        }

        debugStore.addMessage(
            source: "AutostartService",
            message: "Opened Login Items settings pane via \(openedURL.absoluteString)",
            group: "Informal"
        )
    }
}

private extension AutostartService {
    @available(macOS 13.0, *)
    func map(status: SMAppService.Status) -> State {
        switch status {
        case .enabled:
            return .enabled
        case .requiresApproval:
            return .requiresApproval
        case .notRegistered:
            return .disabled
        default:
            return .unknown
        }
    }
}
