import Foundation
import SwiftUI
import ApplicationServices.HIServices

class TileUtils {
    static func validateTileSize(width: CGFloat, height: CGFloat) -> Bool {
        return width >= 150 && height >= 150
    }

    static func calculateTileRect(start: CGPoint, end: CGPoint) -> CGRect {
        let width = abs(end.x - start.x)
        let height = abs(end.y - start.y)
        let startX = min(start.x, end.x)
        let startY = min(start.y, end.y)

        return CGRect(x: startX, y: startY, width: width, height: height)
    }

    static func viewToAbsoluteCoordinates(viewPoint: CGPoint, monitor: Monitor, menuBarHeight: CGFloat) -> CGPoint {
        // Map view-space to absolute: add X by monitor.frameX, add Y by the menu bar height only.
        // We do NOT add frameY here because the window is already positioned at the screen's visibleFrame origin.
        let yOffset = menuBarHeight > 0 ? menuBarHeight : 0
        return CGPoint(
            x: viewPoint.x + monitor.frameX,
            y: viewPoint.y + yOffset
        )
    }

    static func absoluteToViewCoordinates(absolutePoint: CGPoint, monitor: Monitor, menuBarHeight: CGFloat) -> CGPoint {
        let yOffset = menuBarHeight > 0 ? menuBarHeight : 0
        return CGPoint(
            x: absolutePoint.x - monitor.frameX,
            y: absolutePoint.y - yOffset
        )
    }

    static func getMonitorOffset(for monitor: Monitor, in profile: Profile) -> CGFloat {
        return profile.monitors
            .filter { $0.frameX < monitor.frameX }
            .reduce(into: CGFloat(0)) { sum, m in
                sum += CGFloat(m.totalWidth)
            }
    }

    static func isTileWithinMonitorBounds(rect: CGRect, monitor: Monitor) -> Bool {
        return rect.minX >= 0 &&
               rect.maxX <= CGFloat(monitor.totalWidth) &&
               rect.minY >= 0 &&
               rect.maxY <= CGFloat(monitor.totalHeight)
    }

    static func createTile(start: CGPoint, end: CGPoint, profile: Profile, currentMonitor: Monitor, menuBarHeight: CGFloat) -> (Profile, Bool) {
        let rect = calculateTileRect(start: start, end: end)

        let absoluteStart = viewToAbsoluteCoordinates(viewPoint: CGPoint(x: rect.minX, y: rect.minY),
                                                    monitor: currentMonitor,
                                                    menuBarHeight: menuBarHeight)
        let absoluteEnd = viewToAbsoluteCoordinates(viewPoint: CGPoint(x: rect.maxX, y: rect.maxY),
                                                  monitor: currentMonitor,
                                                  menuBarHeight: menuBarHeight)

        guard validateTileSize(width: rect.width, height: rect.height) &&
              isTileWithinMonitorBounds(rect: rect, monitor: currentMonitor) else {
            return (profile, false)
        }

        var updatedProfile = profile

        if let monitorIndex = updatedProfile.monitors.firstIndex(where: { $0.device == currentMonitor.device }) {
            let zIndex = updatedProfile.monitors[monitorIndex].tiles.count

            let tile = Tile(
                id: UUID(),
                startX: Double(absoluteStart.x),
                startY: Double(absoluteStart.y),
                endX: Double(absoluteEnd.x),
                endY: Double(absoluteEnd.y),
                zIndex: zIndex,
                size: "\(Int(rect.width))×\(Int(rect.height))"
            )

            updatedProfile.monitors[monitorIndex].tiles.append(tile)
            return (updatedProfile, true)
        }

        return (profile, false)
    }

    static func updateTilePosition(tile: Tile, newStart: CGPoint, newEnd: CGPoint, profile: Profile, currentMonitor: Monitor, menuBarHeight: CGFloat) -> Profile? {
        let rect = calculateTileRect(start: newStart, end: newEnd)

        let absoluteStart = viewToAbsoluteCoordinates(viewPoint: CGPoint(x: rect.minX, y: rect.minY),
                                                    monitor: currentMonitor,
                                                    menuBarHeight: menuBarHeight)
        let absoluteEnd = viewToAbsoluteCoordinates(viewPoint: CGPoint(x: rect.maxX, y: rect.maxY),
                                                  monitor: currentMonitor,
                                                  menuBarHeight: menuBarHeight)

        var updatedProfile = profile
        if let monitorIndex = profile.monitors.firstIndex(where: { $0.device == currentMonitor.device }),
           let tileIndex = profile.monitors[monitorIndex].tiles.firstIndex(where: { $0.id == tile.id }) {
            var updatedTile = tile
            updatedTile.startX = Double(absoluteStart.x)
            updatedTile.startY = Double(absoluteStart.y)
            updatedTile.endX = Double(absoluteEnd.x)
            updatedTile.endY = Double(absoluteEnd.y)
            // Update the size property
            updatedTile.size = "\(Int(rect.width))×\(Int(rect.height))"

            updatedProfile.monitors[monitorIndex].tiles[tileIndex] = updatedTile
            return updatedProfile
        }
        return nil
    }

    static func deleteTile(tile: Tile, from monitor: Monitor, in profile: Profile) -> Profile {
        var updatedProfile = profile
        if let monitorIndex = profile.monitors.firstIndex(where: { $0.device == monitor.device }) {
            updatedProfile.monitors[monitorIndex].tiles.removeAll { $0.id == tile.id }
        }
        return updatedProfile
    }

    static func handleTileDragEnd(start: CGPoint?, end: CGPoint?, profile: Profile, currentMonitor: Monitor, menuBarHeight: CGFloat) -> Profile? {
        guard let start = start,
              let end = end else {
            return nil
        }

        let (updatedProfile, success) = createTile(start: start, end: end, profile: profile, currentMonitor: currentMonitor, menuBarHeight: menuBarHeight)
        return success ? updatedProfile : nil
    }

    static func generateTileView(tile: Tile, monitor: Monitor, menuBarHeight: CGFloat, isOverlayMode: Bool = false, highlightedTileId: UUID? = nil, onPositionChanged: @escaping (CGPoint, CGPoint) -> Void, onDelete: @escaping () -> Void) -> TilePreviewView {
        let viewStart = absoluteToViewCoordinates(
            absolutePoint: CGPoint(x: tile.startX, y: tile.startY),
            monitor: monitor,
            menuBarHeight: menuBarHeight
        )
        let viewEnd = absoluteToViewCoordinates(
            absolutePoint: CGPoint(x: tile.endX, y: tile.endY),
            monitor: monitor,
            menuBarHeight: menuBarHeight
        )

        return TilePreviewView(
            startPoint: viewStart,
            currentPoint: viewEnd,
            isPreview: false,
            isOverlayMode: isOverlayMode,
            zIndex: tile.zIndex,
            isHighlighted: highlightedTileId == tile.id,
            tileId: tile.id,
            onPositionChanged: onPositionChanged,
            onDelete: onDelete
        )
    }

    @ViewBuilder
    static func tilesForMonitor(_ monitor: Monitor, currentMonitor: Monitor?, profile: Profile, menuBarHeight: CGFloat, isOverlayMode: Bool = false, highlightedTileId: UUID? = nil, onTileUpdate: @escaping (Tile, CGPoint, CGPoint) -> Void, onTileDelete: @escaping (Tile, Monitor) -> Void) -> some View {
        Group {
            if let currentMonitor = currentMonitor,
               currentMonitor.device == monitor.device {
                ForEach(monitor.tiles.sorted(by: { $0.zIndex < $1.zIndex })) { tile in
                    generateTileView(
                        tile: tile,
                        monitor: monitor,
                        menuBarHeight: menuBarHeight,
                        isOverlayMode: isOverlayMode,
                        highlightedTileId: highlightedTileId,
                        onPositionChanged: { newStart, newEnd in
                            onTileUpdate(tile, newStart, newEnd)
                        },
                        onDelete: {
                            onTileDelete(tile, monitor)
                        }
                    )
                }
            }
        }
    }

        static func handleTileDrag(start: CGPoint?, end: CGPoint?, windowController: ProfileEditorViewController, currentMonitor: Monitor?) {
        guard let profile = windowController.updatedProfile,
              let currentMonitor = currentMonitor,
              let updatedProfile = handleTileDragEnd(
                start: start,
                end: end,
                profile: profile,
                currentMonitor: currentMonitor,
                                menuBarHeight: windowController.getMenuBarHeight(for: currentMonitor)
              ) else {
            return
        }

        windowController.updateProfile(updatedProfile)
    }

    static func updateTilePositionWithController(tile: Tile, newStart: CGPoint, newEnd: CGPoint, windowController: ProfileEditorViewController, currentMonitor: Monitor?) {
        guard let profile = windowController.updatedProfile,
              let currentMonitor = currentMonitor,
              let updatedProfile = updateTilePosition(tile: tile, newStart: newStart, newEnd: newEnd, profile: profile, currentMonitor: currentMonitor, menuBarHeight: windowController.getMenuBarHeight(for: currentMonitor)) else {
            return
        }
        windowController.updateProfile(updatedProfile)
    }

    static func deleteTileWithController(tile: Tile, from monitor: Monitor, windowController: ProfileEditorViewController) {
        guard let profile = windowController.updatedProfile else { return }
        let updatedProfile = deleteTile(tile: tile, from: monitor, in: profile)
        windowController.updateProfile(updatedProfile)
    }

    @ViewBuilder
    static func renderTilesForProfile(_ profile: Profile, currentMonitor: Monitor?, windowController: ProfileEditorViewController, highlightedTileId: UUID? = nil) -> some View {
        ForEach(profile.monitors) { monitor in
            tilesForMonitor(
                monitor,
                currentMonitor: currentMonitor,
                profile: profile,
                menuBarHeight: windowController.getMenuBarHeight(for: monitor),
                isOverlayMode: ProfileEditorViewController.isOverlayWindowOpen,  // Pass the overlay mode
                highlightedTileId: highlightedTileId,
                onTileUpdate: { tile, newStart, newEnd in
                    updateTilePositionWithController(
                        tile: tile,
                        newStart: newStart,
                        newEnd: newEnd,
                        windowController: windowController,
                        currentMonitor: currentMonitor
                    )
                },
                onTileDelete: { tile, monitor in
                    deleteTileWithController(
                        tile: tile,
                        from: monitor,
                        windowController: windowController
                    )
                }
            )
        }
    }

    // MARK: - Window Management
    static func isPointInTile(_ point: CGPoint, tile: Tile) -> Bool {
        // Create a CGRect representing the tile bounds
        let tileRect = CGRect(
            x: tile.startX,
            y: tile.startY,
            width: tile.endX - tile.startX,
            height: tile.endY - tile.startY
        )

        // Use the standard contains method for accurate hit-testing
        return tileRect.contains(point)
    }

    static func convertCursorPositionToCGPoint(_ position: CursorPosition) -> CGPoint {
        return position.cgPoint
    }

    /// Finds the tile to highlight under the cursor.
    /// Rules:
    /// 1. When multiple tiles overlap, always pick the one with the highest zIndex (visual stacking order).
    /// 2. Apply a hysteresis region around the previously highlighted tile to prevent flicker when the
    ///    cursor momentarily leaves the core area ("sticky" behaviour).
    /// 3. Provide a forgiving soft zone around each tile so that users can approach an edge for resize
    ///    without the highlight jumping to an adjacent, lower zIndex tile.
    /// - Parameters:
    ///   - cursorPosition: Current cursor (absolute) position.
    ///   - tiles: Candidate tiles for the active monitor.
    ///   - previousHighlightedId: Previously highlighted tile id (if any) for hysteresis.
    ///   - hysteresis: Additional inset/expand distance (in px) for stickiness of previously selected tile.
    ///   - softEdge: Expansion (in px) applied to every tile for hover/highlight purposes only.
    /// - Returns: The tile that should be highlighted, or nil.
    static func findMatchingTile(cursorPosition: CGPoint,
                                 tiles: [Tile],
                                 previousHighlightedId: UUID? = nil,
                                 hysteresis: CGFloat = 6,
                                 softEdge: CGFloat = 4) -> Tile? {

        // Build geometry cache to avoid repeated CGRect construction
        struct TileGeom { let tile: Tile; let core: CGRect; let soft: CGRect }
        let geoms: [TileGeom] = tiles.map { tile in
            let rect = CGRect(x: tile.startX, y: tile.startY, width: tile.endX - tile.startX, height: tile.endY - tile.startY)
            return TileGeom(tile: tile, core: rect, soft: rect.insetBy(dx: -softEdge, dy: -softEdge))
        }

        // 1. If we already have a highlighted tile and the cursor is still within its core OR hysteresis ring, keep it.
        if let prevId = previousHighlightedId, let prevGeom = geoms.first(where: { $0.tile.id == prevId }) {
            let stickyRect = prevGeom.core.insetBy(dx: -hysteresis, dy: -hysteresis)
            if stickyRect.contains(cursorPosition) {
                // Stay on previous; DO NOT switch even if overlapping higher zIndex tile is also under cursor.
                return prevGeom.tile
            }
        }

        // 2. We left the sticky region -> choose a new tile if any core contains the cursor, pick highest zIndex.
        let coreHits = geoms.filter { $0.core.contains(cursorPosition) }
        if !coreHits.isEmpty {
            return coreHits.sorted { $0.tile.zIndex > $1.tile.zIndex }.first!.tile
        }

        // 3. No core hits: allow soft-edge expansion to select a tile (improves edge targeting) outside sticky region.
        let softHits = geoms.filter { $0.soft.contains(cursorPosition) }
        if !softHits.isEmpty {
            return softHits.sorted { $0.tile.zIndex > $1.tile.zIndex }.first!.tile
        }

        return nil
    }

    static func setupOverlayWindow(rect: NSRect) -> NSWindow {
        let window = NSWindow(
            contentRect: rect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        window.isOpaque = false
        window.hasShadow = false
        window.level = .floating
        window.ignoresMouseEvents = true
        window.backgroundColor = .clear
        window.collectionBehavior = [.stationary, .canJoinAllSpaces]

        let highlightView = NSView(frame: NSRect(x: 0, y: 0, width: rect.width, height: rect.height))
        highlightView.wantsLayer = true
        highlightView.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.3).cgColor
        highlightView.autoresizingMask = [.width, .height]

        window.contentView = highlightView
        return window
    }

    static func calculateOverlayRect(for tile: Tile, monitor: Monitor, padding: CGFloat = 1.0) -> NSRect {
        let screenHeight = monitor.totalHeight

        return NSRect(
            x: CGFloat(tile.startX) - padding,
            y: (screenHeight - CGFloat(tile.endY)) - padding,
            width: CGFloat(tile.endX - tile.startX) + (padding * 2),
            height: CGFloat(tile.endY - tile.startY) + (padding * 2)
        )
    }

    static func setWindowFrame(window: AXUIElement, tile: Tile) -> (positionSuccess: Bool, sizeSuccess: Bool) {
        let position = AXValue.from(CGPoint(x: tile.startX, y: tile.startY))
        let size = AXValue.from(CGSize(width: tile.endX - tile.startX,
                                     height: tile.endY - tile.startY))

        let posResult = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        let sizeResult = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, size)

        return (posResult == .success, sizeResult == .success)
    }

    static func getWindowForPid(_ pid: String) -> AXUIElement? {
        guard let pidInt = Int32(pid) else { return nil }

        let app = AXUIElementCreateApplication(pidInt)
        var window: AnyObject?

        let result = AXUIElementCopyAttributeValue(
            app,
            kAXFocusedWindowAttribute as CFString,
            &window
        )

        return result == .success ? (window as! AXUIElement) : nil
    }
}

// Move AXValue extension here and make it internal (default) access
extension AXValue {
    static func from(_ point: CGPoint) -> AXValue {
        var point = point
        return AXValueCreate(.cgPoint, &point)!
    }

    static func from(_ size: CGSize) -> AXValue {
        var size = size
        return AXValueCreate(.cgSize, &size)!
    }
}
