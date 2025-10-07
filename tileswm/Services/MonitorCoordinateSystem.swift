import Foundation
import AppKit
import CoreGraphics

/// MonitorCoordinateSystem provides a reliable per-monitor coordinate system abstraction.
/// It exposes a registry of active displays and helpers to convert between global and per-monitor local coordinates.
enum MonitorCoordinateSystem {
    /// Represents a physical display with its global frame and local bounds.
    struct Monitor: Identifiable, Equatable {
        /// CGDirectDisplayID of the display
        let id: CGDirectDisplayID
        /// Human-readable name (NSScreen.localizedName)
        let name: String
        /// Backing scale factor (pixels per point)
        let scaleFactor: CGFloat
        /// Global frame in macOS global coordinate space (origin may be negative)
        let frameInGlobal: CGRect
        /// Local bounds (origin 0,0; size in points)
        let boundsInLocal: CGRect

        var identifier: CGDirectDisplayID { id }

        // MARK: - Conversions
        /// Convert a point from global space into this monitor's local space (both use top-left origin in points).
        func globalToLocal(_ p: CGPoint) -> CGPoint {
            CGPoint(x: p.x - frameInGlobal.origin.x,
                    y: p.y - frameInGlobal.origin.y)
        }

        /// Convert a rect from global space into this monitor's local space.
        func globalToLocal(_ r: CGRect) -> CGRect {
            CGRect(x: r.origin.x - frameInGlobal.origin.x,
                   y: r.origin.y - frameInGlobal.origin.y,
                   width: r.size.width,
                   height: r.size.height)
        }

        /// Convert a point from this monitor's local space to global space.
        func localToGlobal(_ p: CGPoint) -> CGPoint {
            CGPoint(x: frameInGlobal.origin.x + p.x,
                    y: frameInGlobal.origin.y + p.y)
        }

        /// Convert a rect from this monitor's local space to global space.
        func localToGlobal(_ r: CGRect) -> CGRect {
            CGRect(x: frameInGlobal.origin.x + r.origin.x,
                   y: frameInGlobal.origin.y + r.origin.y,
                   width: r.size.width,
                   height: r.size.height)
        }
    }
}

/// Singleton registry that tracks active monitors and listens for system changes.
final class MonitorManager: ObservableObject {
    static let shared = MonitorManager()

    /// Current snapshot of monitors. Order follows NSScreen.screens order.
    @Published private(set) var monitors: [MonitorCoordinateSystem.Monitor] = []

    private var observation: NSObjectProtocol?

    private init() {
        rebuildCache()
        observation = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.rebuildCache()
        }
    }

    deinit {
        if let observation { NotificationCenter.default.removeObserver(observation) }
    }

    /// Refresh the monitors cache by enumerating all connected screens.
    func rebuildCache() {
        let screens = NSScreen.screens
        var result: [MonitorCoordinateSystem.Monitor] = []
        for screen in screens {
            guard let idNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { continue }
            let displayID = CGDirectDisplayID(truncating: idNumber)

            // Use CGDisplayBounds (pixels) then convert to points using backing scale factor.
            let boundsPx = CGDisplayBounds(displayID)

            // Calculate logical size in points using pixels/scale.
            let pixelWidth = CGFloat(CGDisplayPixelsWide(displayID))
            let pixelHeight = CGFloat(CGDisplayPixelsHigh(displayID))
            let scale = screen.backingScaleFactor
            let localSize = CGSize(width: pixelWidth / max(scale, 1),
                                   height: pixelHeight / max(scale, 1))

            // Convert global frame to points by dividing by scale
            let globalBounds = CGRect(x: boundsPx.origin.x / max(scale, 1),
                                      y: boundsPx.origin.y / max(scale, 1),
                                      width: boundsPx.size.width / max(scale, 1),
                                      height: boundsPx.size.height / max(scale, 1))

            let monitor = MonitorCoordinateSystem.Monitor(
                id: displayID,
                name: screen.localizedName,
                scaleFactor: scale,
                frameInGlobal: globalBounds,
                boundsInLocal: CGRect(origin: .zero, size: localSize)
            )
            result.append(monitor)
        }
        self.monitors = result
    }

    /// Find the monitor that contains the provided global point. If multiple contain, returns the first match (frontmost heuristic is out of scope).
    func monitor(containingGlobalPoint p: CGPoint) -> MonitorCoordinateSystem.Monitor? {
        return monitors.first { $0.frameInGlobal.contains(p) }
    }

    /// Lookup by display ID
    func monitor(withID id: CGDirectDisplayID) -> MonitorCoordinateSystem.Monitor? {
        return monitors.first { $0.id == id }
    }

    /// Convenience: find display ID by NSScreen.localizedName
    func displayID(forName name: String) -> CGDirectDisplayID? {
        return monitors.first(where: { $0.name == name })?.id
    }
}

// MARK: - Public API helpers

/// Convert a point that is expressed in the global macOS coordinate space to the local space of the monitor that contains it.
/// - Returns: The monitor and the converted local point, or nil if none contains it.
func globalPointToLocal(_ p: CGPoint) -> (monitor: MonitorCoordinateSystem.Monitor, local: CGPoint)? {
    let mgr = MonitorManager.shared
    guard let m = mgr.monitor(containingGlobalPoint: p) else { return nil }
    return (m, m.globalToLocal(p))
}

/// Convert a rectangle that is expressed relative to a specific monitor into global coordinates.
/// - Parameters:
///   - r: The rect in local (per-monitor) coordinates.
///   - monitorID: The CGDirectDisplayID of the monitor.
/// - Returns: The rect in global coordinates, or nil if the monitor could not be found.
func rectInMonitor(_ r: CGRect, on monitorID: CGDirectDisplayID) -> CGRect? {
    let mgr = MonitorManager.shared
    guard let m = mgr.monitor(withID: monitorID) else { return nil }
    return m.localToGlobal(r)
}
