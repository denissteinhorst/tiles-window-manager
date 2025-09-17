//
//  XPCServiceClient.swift
//  TilesWM
//
//  Manages a persistent connection to the embedded XPC service and provides
//  a simple test method to verify communication.
//

import Foundation
import XPC

final class XPCServiceClient {
    static let shared = XPCServiceClient()

    // Service name must match the XPC service's bundle identifier
    private let serviceName = "dev.steinhorst.tileswm.xpcservicehelper.tileswm-xpc"
    private var session: XPCSession?
    private let queue = DispatchQueue(label: "dev.steinhorst.tileswm.xpc.client", qos: .userInitiated)

    private init() {}

    private func ensureSession() throws -> XPCSession {
        if let session = session { return session }
        let newSession = try XPCSession(xpcService: serviceName)
        session = newSession
        return newSession
    }

    // Codable types matching the XPC service definitions
    private struct CalculationRequest: Codable {
        let firstNumber: Int
        let secondNumber: Int
    }

    private struct CalculationResponse: Codable {
        let result: Int
    }

    /// Sends a simple request to the XPC helper and logs the response.
    func testConnection() {
        queue.async { [weak self] in
            guard let self = self else { return }
            do {
                let session = try self.ensureSession()
                let request = CalculationRequest(firstNumber: 23, secondNumber: 19)
                let reply = try session.sendSync(request)
                let response = try reply.decode(as: CalculationResponse.self)
                print("[TilesWM] XPC helper responded with result: \(response.result)")
            } catch {
                print("[TilesWM] XPC helper test failed: \(error.localizedDescription)")
            }
        }
    }

    /// Establishes a session eagerly so the XPC service launches with the app.
    func warmUp() {
        queue.async { [weak self] in
            guard let self = self else { return }
            do {
                let session = try self.ensureSession()
                // Send a tiny request to trigger the service launch immediately.
                let request = CalculationRequest(firstNumber: 0, secondNumber: 0)
                _ = try session.sendSync(request)
                print("[TilesWM] XPC service warmed up (service launched)")
            } catch {
                print("[TilesWM] XPC warm-up failed: \(error.localizedDescription)")
            }
        }
    }
}
