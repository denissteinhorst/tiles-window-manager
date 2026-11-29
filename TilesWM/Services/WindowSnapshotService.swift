// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import AppKit
import CoreGraphics

/// Builds a Profile from the current on-screen windows, mapping them into per-monitor local tiles.
/// Uses CGWindowList (no AX permission required). Coordinates are handled per-monitor using MonitorManager.
final class WindowSnapshotService {
    static let shared = WindowSnapshotService()

    private let debugStore = DebugStore.shared

    private init() {}

    /// Create a profile with monitors matching the current configuration and tiles derived from on-screen windows.
    /// - Returns: A Profile or nil if no eligible windows were found.
    func buildAutoMappedProfile() -> Profile? {
        let selfPid = ProcessInfo.processInfo.processIdentifier

        guard let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            debugStore.addMessage(source: "WindowSnapshotService", message: "CGWindowListCopyWindowInfo returned nil", group: "Error")
            return nil
        }

        // Runtime monitors (with per-monitor conversion helpers)
        let runtimeMonitors = MonitorManager.shared.monitors
        if runtimeMonitors.isEmpty {
            debugStore.addMessage(source: "WindowSnapshotService", message: "No runtime monitors detected", group: "Error")
            return nil
        }

        // Prepare a collector keyed by monitor name
        var tilesByMonitor: [String: [Tile]] = [:]

    // Enumerate windows front-to-back; record a descending z-index so frontmost gets highest
    // CG docs: list is ordered from front to back.
        let totalCount = windowList.count
        var processed = 0

    for (idx, entry) in windowList.enumerated() {
            // Filter to normal layer windows
            let layer = entry[kCGWindowLayer as String] as? Int ?? -1
            guard layer == 0 else { continue }

            // Exclude our own windows (by PID) and any that clearly belong to TilesWM by name/title
            if let pid = entry[kCGWindowOwnerPID as String] as? pid_t, pid == selfPid { continue }
            let ownerName = (entry[kCGWindowOwnerName as String] as? String) ?? ""
            let windowName = (entry[kCGWindowName as String] as? String) ?? ""
            if ownerName.localizedCaseInsensitiveContains("tileswm") ||
               windowName.localizedCaseInsensitiveContains("tileswm") {
                continue
            }
            // Skip fully transparent or zero-alpha windows
            if let alpha = entry[kCGWindowAlpha as String] as? Double, alpha <= 0.01 { continue }

            // Extract bounds in global points (CGWindowList provides bounds in the global display coordinate space; treat as points)
            guard let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
                  let windowRectGlobal = Self.rectFromWindowBoundsDict(boundsDict) else { continue }

            // Skip tiny windows (tooltips/utility popups)
            guard windowRectGlobal.width >= 40, windowRectGlobal.height >= 40 else { continue }

            let zIndex = totalCount - idx // higher for more frontmost

            // Determine the single best-overlap monitor (no splitting across monitors) using pixel-space intersection
            var best: (monitor: MonitorCoordinateSystem.Monitor, interPx: CGRect)? = nil
            for m in runtimeMonitors {
                let boundsPx = CGDisplayBounds(m.id)
                let interPx = windowRectGlobal.intersection(boundsPx)
                if interPx.isNull || interPx.isEmpty { continue }
                let areaPx = interPx.width * interPx.height
                if areaPx <= 0 { continue }
                if let currentBest = best {
                    let bestAreaPx = currentBest.interPx.width * currentBest.interPx.height
                    if areaPx > bestAreaPx { best = (m, interPx) }
                } else {
                    best = (m, interPx)
                }
            }

            guard let chosen = best else { continue }

            // Convert chosen pixel intersection into LOCAL POINTS for the chosen monitor.
            // Use effective per-axis points-per-pixel to handle scaled modes (points != pixels/scale).
            let boundsPx = CGDisplayBounds(chosen.monitor.id)
            guard let screen = NSScreen.screens.first(where: { $0.localizedName == chosen.monitor.name }) else { continue }
            let framePts = screen.frame.size
            let sx = framePts.width / max(boundsPx.width, 1)
            let sy = framePts.height / max(boundsPx.height, 1)
            let local = CGRect(
                x: (chosen.interPx.origin.x - boundsPx.origin.x) * sx,
                y: (chosen.interPx.origin.y - boundsPx.origin.y) * sy,
                width: chosen.interPx.size.width * sx,
                height: chosen.interPx.size.height * sy
            )
            let bounds = chosen.monitor.boundsInLocal
            // First clamp to the monitor's full local bounds to avoid precision issues
            let clampedFull = CGRect(
                x: max(0, local.origin.x),
                y: max(0, local.origin.y),
                width: min(bounds.width - max(0, local.origin.x), local.width),
                height: min(bounds.height - max(0, local.origin.y), local.height)
            )
            guard clampedFull.width > 0, clampedFull.height > 0 else { continue }

            // Compute menu bar height for this monitor; on secondary displays this is typically 0.
            let menuBarHeight = getMacOsTaskbarHeight(forMonitor: chosen.monitor.name)
            // Visible area in local coords starts at y = menuBarHeight (top-left origin)
            let visibleLocal = CGRect(x: 0,
                                      y: menuBarHeight,
                                      width: bounds.width,
                                      height: max(0, bounds.height - menuBarHeight))
            // Intersect with the visible area to discard any portion hidden under the menu bar
            let clippedToVisible = clampedFull.intersection(visibleLocal)
            guard !clippedToVisible.isNull, !clippedToVisible.isEmpty else { continue }

            // Rebase Y so 0 is the top of the visible area (i.e., subtract menu bar height)
            let normalized = CGRect(x: clippedToVisible.origin.x,
                                    y: clippedToVisible.origin.y - menuBarHeight,
                                    width: clippedToVisible.width,
                                    height: clippedToVisible.height)

            let startX = Double(normalized.minX)
            let startY = Double(normalized.minY)
            let endX = Double(normalized.maxX)
            let endY = Double(normalized.maxY)

            let w = max(0, Int(normalized.width.rounded()))
            let h = max(0, Int(normalized.height.rounded()))
            let ix = Int(normalized.minX.rounded())
            let iy = Int(normalized.minY.rounded())
            let sizeStr = "\(w)x\(h) (\(ix):\(iy))"

            let tile = Tile(startX: startX, startY: startY, endX: endX, endY: endY, zIndex: zIndex, size: sizeStr)
            tilesByMonitor[chosen.monitor.name, default: []].append(tile)
            debugStore.addMessage(
                source: "WindowSnapshotService",
                message: "Mapped window -> monitor=\(chosen.monitor.name) local=(x: \(Int(startX)), y: \(Int(startY)), w: \(Int(normalized.width)), h: \(Int(normalized.height))) monitorFramePts=(w: \(Int(chosen.monitor.boundsInLocal.width)), h: \(Int(chosen.monitor.boundsInLocal.height)))",
                group: "Debug"
            )
            processed += 1
        }

        guard processed > 0 else {
            debugStore.addMessage(source: "WindowSnapshotService", message: "No windows produced tiles (none matched filters or monitors)", group: "Informal")
            return nil
        }

        // Reassign zIndex per monitor based on window area:
        //  - Larger windows => lower zIndex (drawn underneath)
        //  - Smaller windows => higher zIndex (drawn above)
        // Tie-breaker: original zIndex ascending (so front-most ends up later, thus higher final zIndex among equals)
        for (name, tiles) in tilesByMonitor {
            var sorted = tiles.sorted { a, b in
                let areaA = (a.endX - a.startX) * (a.endY - a.startY)
                let areaB = (b.endX - b.startX) * (b.endY - b.startY)
                if areaA != areaB { return areaA > areaB } // larger first
                return a.zIndex < b.zIndex // original back-to-front order (smaller first)
            }
            for idx in sorted.indices {
                sorted[idx].zIndex = idx
            }
            tilesByMonitor[name] = sorted
        }

        // Build Profile monitors from the current connected screens (Profile.Model)
        var profileMonitors = getConnectedScreens()
        for i in 0..<profileMonitors.count {
            let deviceName = profileMonitors[i].device
            if let tiles = tilesByMonitor[deviceName] {
                profileMonitors[i].tiles = tiles
            } else {
                profileMonitors[i].tiles = []
            }
        }

        let name = Self.generateName()
        let profile = Profile(name: name, monitors: profileMonitors, isActive: false)
        return profile
    }

    // MARK: - Helpers

    private static func rectFromWindowBoundsDict(_ dict: [String: Any]) -> CGRect? {
        // Prefer the standard dictionaryRepresentation initializer when available
        if let cf = dict as CFDictionary?, let r = CGRect(dictionaryRepresentation: cf) {
            return r
        }
        // Fallback manual parse
        func cgFloat(_ value: Any?) -> CGFloat? {
            if let n = value as? NSNumber { return CGFloat(truncating: n) }
            if let d = value as? Double { return CGFloat(d) }
            if let i = value as? Int { return CGFloat(i) }
            return nil
        }
        guard let x = cgFloat(dict["X"]),
              let y = cgFloat(dict["Y"]),
              let w = cgFloat(dict["Width"]),
              let h = cgFloat(dict["Height"]) else { return nil }
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private static func generateName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return "Auto Map \(formatter.string(from: Date()))"
    }
}
