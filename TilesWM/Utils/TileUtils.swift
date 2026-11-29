// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import SwiftUI
import ApplicationServices.HIServices

class TileUtils {
    // MARK: - Snapping Configuration
    private static let snapThreshold: CGFloat = 8          // Distance within which edges snap
    private static let minTileSize: CGFloat = 150          // Keep in sync with validateTileSize
    static let adjacencyTolerance: CGFloat = 1.0           // Max gap to consider tiles touching
    static let overlapThreshold: CGFloat = 8.0             // Required shared span when linking edges

    // Public accessor for snap threshold (used by live resize snapping in views)
    static var snapThresholdValue: CGFloat { snapThreshold }

    private enum TileEdge {
        case left, right, top, bottom
    }

    // MARK: - Snapping Helpers
    /// Returns the tile's rect in VIEW coordinates (monitor-local coordinates map 1:1 to view space here)
    static func viewRect(for tile: Tile, monitor: Monitor, menuBarHeight: CGFloat) -> CGRect {
        let start = CGPoint(x: tile.startX, y: tile.startY)
        let end = CGPoint(x: tile.endX, y: tile.endY)
        return CGRect(x: min(start.x, end.x),
                      y: min(start.y, end.y),
                      width: abs(end.x - start.x),
                      height: abs(end.y - start.y))
    }

    /// Classifies the drag intention (move vs which edges are being resized) by comparing original and new rects.
    private struct DragComponents: OptionSet {
        let rawValue: Int
        static let moveX   = DragComponents(rawValue: 1 << 0)
        static let moveY   = DragComponents(rawValue: 1 << 1)
        static let left    = DragComponents(rawValue: 1 << 2)
        static let right   = DragComponents(rawValue: 1 << 3)
        static let top     = DragComponents(rawValue: 1 << 4)
        static let bottom  = DragComponents(rawValue: 1 << 5)
    }

    private static func classifyDrag(original: CGRect, proposed: CGRect) -> DragComponents {
        var components: DragComponents = []

        // Treat near-identical size as a move along that axis.
        let widthDiff = abs(proposed.width - original.width)
        let heightDiff = abs(proposed.height - original.height)

        if widthDiff < 1.0 { components.insert(.moveX) }
        if heightDiff < 1.0 { components.insert(.moveY) }

        // Edge deltas for resize detection when size changed meaningfully
        let dxLeft = proposed.minX - original.minX
        let dxRight = proposed.maxX - original.maxX
        let dyTop = proposed.minY - original.minY
        let dyBottom = proposed.maxY - original.maxY

        if !components.contains(.moveX) {
            if abs(dxLeft) > 0.1 { components.insert(.left) }
            if abs(dxRight) > 0.1 { components.insert(.right) }
        }
        if !components.contains(.moveY) {
            if abs(dyTop) > 0.1 { components.insert(.top) }
            if abs(dyBottom) > 0.1 { components.insert(.bottom) }
        }

        // Fallback: if both sides on an axis moved almost equally, still treat as move (handles rounding cases)
        if !components.contains(.moveX) && abs(dxLeft - dxRight) < 0.75 { components.insert(.moveX); components.remove([.left, .right]) }
        if !components.contains(.moveY) && abs(dyTop - dyBottom) < 0.75 { components.insert(.moveY); components.remove([.top, .bottom]) }

        return components
    }

    /// Apply snapping to a proposed rect (in view coordinates) relative to other tiles and monitor bounds.
    /// - Parameters:
    ///   - original: Original rect of the tile before drag began.
    ///   - proposed: Proposed rect after user drag (view coordinates).
    ///   - currentTile: The tile being modified (to exclude from comparisons).
    ///   - profile: Current profile state.
    ///   - monitor: Active monitor.
    ///   - menuBarHeight: Menu bar offset.
    ///   - shouldSnap: Pass `false` to skip magnetic snapping while still enforcing bounds.
    /// - Returns: Snapped start & end points (view coordinates) to feed back into update logic.
    static func applySnappingToRect(original: CGRect,
                                    proposed: CGRect,
                                    currentTile: Tile,
                                    profile: Profile,
                                    monitor: Monitor,
                                    menuBarHeight: CGFloat,
                                    shouldSnap: Bool = true) -> (CGPoint, CGPoint) {

        var snapped = proposed
    let monitorWidth = max(0, CGFloat(monitor.totalWidth))
    let monitorHeight = max(0, CGFloat(monitor.totalHeight) - menuBarHeight)

        if shouldSnap {
            let dragType = classifyDrag(original: original, proposed: proposed)

            // Collect candidate edges (view coordinates)
            let otherRects: [CGRect] = profile.monitors
                .first(where: { $0.device == monitor.device })?
                .tiles
                .filter { $0.id != currentTile.id }
                .map { viewRect(for: $0, monitor: monitor, menuBarHeight: menuBarHeight) } ?? []

            let horizontalSnapTargets: [CGFloat] = ([CGFloat(0), monitorWidth] + otherRects.flatMap { [$0.minX, $0.maxX] }).uniqueSorted()
            let verticalSnapTargets: [CGFloat] = ([CGFloat(0), monitorHeight] + otherRects.flatMap { [$0.minY, $0.maxY] }).uniqueSorted()

            func snap(value: CGFloat, targets: [CGFloat]) -> CGFloat {
                guard let nearest = targets.min(by: { abs($0 - value) < abs($1 - value) }), abs(nearest - value) <= snapThreshold else { return value }
                return nearest
            }

            // Movement: shift whole rect so the nearest edge snaps.
            if dragType.contains(.moveX) {
                // Determine best delta by considering left & right edges
                let left = snapped.minX
                let right = snapped.maxX
                let snapLeft = snap(value: left, targets: horizontalSnapTargets)
                let snapRight = snap(value: right, targets: horizontalSnapTargets)
                let deltaLeft = snapLeft - left
                let deltaRight = snapRight - right
                let dx = abs(deltaLeft) < abs(deltaRight) ? deltaLeft : deltaRight
                snapped.origin.x += dx
            } else {
                if dragType.contains(.left) {
                    let newLeft = snap(value: snapped.minX, targets: horizontalSnapTargets)
                    let delta = newLeft - snapped.minX
                    snapped.origin.x += delta
                    snapped.size.width -= delta
                }
                if dragType.contains(.right) {
                    let newRight = snap(value: snapped.maxX, targets: horizontalSnapTargets)
                    snapped.size.width += (newRight - snapped.maxX)
                }
            }

            if dragType.contains(.moveY) {
                let top = snapped.minY
                let bottom = snapped.maxY
                let snapTop = snap(value: top, targets: verticalSnapTargets)
                let snapBottom = snap(value: bottom, targets: verticalSnapTargets)
                let deltaTop = snapTop - top
                let deltaBottom = snapBottom - bottom
                let dy = abs(deltaTop) < abs(deltaBottom) ? deltaTop : deltaBottom
                snapped.origin.y += dy
            } else {
                if dragType.contains(.top) {
                    let newTop = snap(value: snapped.minY, targets: verticalSnapTargets)
                    let delta = newTop - snapped.minY
                    snapped.origin.y += delta
                    snapped.size.height -= delta
                }
                if dragType.contains(.bottom) {
                    let newBottom = snap(value: snapped.maxY, targets: verticalSnapTargets)
                    snapped.size.height += (newBottom - snapped.maxY)
                }
            }
        }

        // Enforce bounds & minimum size
        if snapped.width < minTileSize { snapped.size.width = max(minTileSize, original.width) }
        if snapped.height < minTileSize { snapped.size.height = max(minTileSize, original.height) }
        if snapped.minX < 0 { snapped.origin.x = 0 }
        if snapped.minY < 0 { snapped.origin.y = 0 }
        if snapped.maxX > monitorWidth {
            let adjustedOrigin = monitorWidth - snapped.width
            snapped.origin.x = monitorWidth > 0 ? max(0, adjustedOrigin) : 0
        }
        if snapped.maxY > monitorHeight {
            let adjustedOrigin = monitorHeight - snapped.height
            snapped.origin.y = monitorHeight > 0 ? max(0, adjustedOrigin) : 0
        }

        let start = CGPoint(x: snapped.minX, y: snapped.minY)
        let end = CGPoint(x: snapped.maxX, y: snapped.maxY)
        return (start, end)
    }

    // (Removed unused prepareEdgeTargets helper)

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

    // Monitor-local <-> view coordinates are identical in the editor context.
    static func localToViewCoordinates(localPoint: CGPoint, monitor: Monitor, menuBarHeight: CGFloat) -> CGPoint { localPoint }
    static func viewToLocalCoordinates(viewPoint: CGPoint, monitor: Monitor, menuBarHeight: CGFloat) -> CGPoint { viewPoint }

    static func getMonitorOffset(for monitor: Monitor, in profile: Profile) -> CGFloat {
        return profile.monitors
            .filter { $0.frameX < monitor.frameX }
            .reduce(into: CGFloat(0)) { sum, m in
                sum += CGFloat(m.totalWidth)
            }
    }

    static func isTileWithinMonitorBounds(rect: CGRect, monitor: Monitor, menuBarHeight: CGFloat) -> Bool {
        let widthLimit = max(0, CGFloat(monitor.totalWidth))
        let heightLimit = max(0, CGFloat(monitor.totalHeight) - menuBarHeight)

        return rect.minX >= 0 &&
               rect.maxX <= widthLimit &&
               rect.minY >= 0 &&
               rect.maxY <= heightLimit
    }

    static func clampRectToMonitor(_ rect: CGRect, monitor: Monitor, menuBarHeight: CGFloat) -> CGRect {
        var clamped = rect.standardized
        let maxWidth = max(0, CGFloat(monitor.totalWidth))
        let visibleHeight = max(0, CGFloat(monitor.totalHeight) - menuBarHeight)

        if maxWidth == 0 || visibleHeight == 0 {
            return CGRect(origin: .zero, size: CGSize(width: maxWidth, height: visibleHeight))
        }

        clamped.origin.x = max(0, clamped.origin.x)
        clamped.origin.y = max(0, clamped.origin.y)

        if clamped.width >= maxWidth {
            clamped.origin.x = 0
            clamped.size.width = maxWidth
        } else if clamped.maxX > maxWidth {
            let overflow = clamped.maxX - maxWidth
            clamped.origin.x = max(0, clamped.origin.x - overflow)
            clamped.size.width = min(clamped.size.width, maxWidth - clamped.origin.x)
        }

        if clamped.height >= visibleHeight {
            clamped.origin.y = 0
            clamped.size.height = visibleHeight
        } else if clamped.maxY > visibleHeight {
            let overflow = clamped.maxY - visibleHeight
            clamped.origin.y = max(0, clamped.origin.y - overflow)
            clamped.size.height = min(clamped.size.height, visibleHeight - clamped.origin.y)
        }

        clamped.size.width = max(0, clamped.size.width)
        clamped.size.height = max(0, clamped.size.height)

        return clamped
    }

    static func createTile(start: CGPoint, end: CGPoint, profile: Profile, currentMonitor: Monitor, menuBarHeight: CGFloat) -> (Profile, Bool) {
        let rawRect = calculateTileRect(start: start, end: end)
        let clampedRect = clampRectToMonitor(rawRect, monitor: currentMonitor, menuBarHeight: menuBarHeight)

        guard validateTileSize(width: clampedRect.width, height: clampedRect.height) &&
              isTileWithinMonitorBounds(rect: clampedRect, monitor: currentMonitor, menuBarHeight: menuBarHeight) else {
            return (profile, false)
        }

        var updatedProfile = profile

        if let monitorIndex = updatedProfile.monitors.firstIndex(where: { $0.device == currentMonitor.device }) {
            // Calculate next available zIndex by finding the maximum zIndex and adding 1
            let zIndex = (updatedProfile.monitors[monitorIndex].tiles.map { $0.zIndex }.max() ?? -1) + 1

            let tile = Tile(
                id: UUID(),
                startX: Double(clampedRect.minX),
                startY: Double(clampedRect.minY),
                endX: Double(clampedRect.maxX),
                endY: Double(clampedRect.maxY),
                zIndex: zIndex,
                size: "\(Int(clampedRect.width))×\(Int(clampedRect.height))"
            )

            updatedProfile.monitors[monitorIndex].tiles.append(tile)
            return (updatedProfile, true)
        }

        return (profile, false)
    }

    static func updateTilePosition(tile: Tile, newStart: CGPoint, newEnd: CGPoint, profile: Profile, currentMonitor: Monitor, menuBarHeight: CGFloat) -> Profile? {
        let rect = calculateTileRect(start: newStart, end: newEnd)

        var updatedProfile = profile
        if let monitorIndex = profile.monitors.firstIndex(where: { $0.device == currentMonitor.device }),
           let tileIndex = profile.monitors[monitorIndex].tiles.firstIndex(where: { $0.id == tile.id }) {
            var updatedTile = tile
            updatedTile.startX = Double(rect.minX)
            updatedTile.startY = Double(rect.minY)
            updatedTile.endX = Double(rect.maxX)
            updatedTile.endY = Double(rect.maxY)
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

    static func duplicateTile(tile: Tile, on monitor: Monitor, in profile: Profile) -> Profile {
        var updatedProfile = profile
        guard let monitorIndex = updatedProfile.monitors.firstIndex(where: { $0.device == monitor.device }) else { return profile }
        var tiles = updatedProfile.monitors[monitorIndex].tiles
        // Calculate next available zIndex by finding the maximum zIndex and adding 1
        let nextZ = (tiles.map { $0.zIndex }.max() ?? -1) + 1
    // Slight offset (now doubled: 48pt right and 48pt down), clamped into monitor bounds and min size preserved
    let dx: CGFloat = 48
    let dy: CGFloat = 48
        var startX = max(0, CGFloat(tile.startX) + dx)
        var startY = max(0, CGFloat(tile.startY) + dy)
    let endX = min(CGFloat(monitor.totalWidth), CGFloat(tile.endX) + dx)
    let endY = min(CGFloat(monitor.totalHeight), CGFloat(tile.endY) + dy)
        var width = max(150, endX - startX)
        var height = max(150, endY - startY)
        // Ensure duplicated tile fits within bounds after min-size enforcement
        width = min(width, CGFloat(monitor.totalWidth) - startX)
        height = min(height, CGFloat(monitor.totalHeight) - startY)
        // If still negative due to extreme offset, clamp start
        if width < 150 { startX = max(0, CGFloat(monitor.totalWidth) - 150); width = 150 }
        if height < 150 { startY = max(0, CGFloat(monitor.totalHeight) - 150); height = 150 }

        let dup = Tile(
            id: UUID(),
            startX: Double(startX),
            startY: Double(startY),
            endX: Double(startX + width),
            endY: Double(startY + height),
            zIndex: nextZ,
            size: "\(Int(width))×\(Int(height))"
        )
        tiles.append(dup)
        updatedProfile.monitors[monitorIndex].tiles = tiles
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

    static func generateTileView(tile: Tile, monitor: Monitor, menuBarHeight: CGFloat, isOverlayMode: Bool = false, tileOverlayOpacity: Double? = nil, highlightedTileId: UUID? = nil, onPositionChanged: @escaping (CGPoint, CGPoint, Set<UUID>?, Bool) -> Void, onDelete: @escaping () -> Void, onDuplicate: @escaping () -> Void) -> TilePreviewView {
        let viewStart = CGPoint(x: tile.startX, y: tile.startY)
        let viewEnd = CGPoint(x: tile.endX, y: tile.endY)

        return TilePreviewView(
            startPoint: viewStart,
            currentPoint: viewEnd,
            isPreview: false,
            isOverlayMode: isOverlayMode,
            zIndex: tile.zIndex,
            isHighlighted: highlightedTileId == tile.id,
            tileId: tile.id,
            monitor: monitor,
            menuBarHeight: menuBarHeight,
            allTiles: monitor.tiles,
            onPositionChanged: onPositionChanged,
            onDelete: onDelete,
            onDuplicate: onDuplicate,
            tileFillOpacity: tileOverlayOpacity
        )
    }

    @ViewBuilder
    static func tilesForMonitor(_ monitor: Monitor, currentMonitor: Monitor?, profile: Profile, menuBarHeight: CGFloat, isOverlayMode: Bool = false, highlightedTileId: UUID? = nil, onTileUpdate: @escaping (Tile, CGPoint, CGPoint, Set<UUID>?, Bool) -> Void, onTileDelete: @escaping (Tile, Monitor) -> Void, onTileDuplicate: @escaping (Tile, Monitor) -> Void) -> some View {
        Group {
            if let currentMonitor = currentMonitor,
               currentMonitor.device == monitor.device {
                ForEach(monitor.tiles.sorted(by: { $0.zIndex < $1.zIndex })) { tile in
                    let effectiveTileOpacity = isOverlayMode ? profile.tileOverlayOpacity : (profile.tileOverlayOpacity * 0.5)
                    generateTileView(
                        tile: tile,
                        monitor: monitor,
                        menuBarHeight: menuBarHeight,
                        isOverlayMode: isOverlayMode,
                        tileOverlayOpacity: effectiveTileOpacity,
                        highlightedTileId: highlightedTileId,
                        onPositionChanged: { newStart, newEnd, linkedIDs, disableSnapping in
                            onTileUpdate(tile, newStart, newEnd, linkedIDs, disableSnapping)
                        },
                        onDelete: { onTileDelete(tile, monitor) },
                        onDuplicate: { if !isOverlayMode { onTileDuplicate(tile, monitor) } }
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

    private typealias NeighborInfo = (tile: Tile, rect: CGRect)

    private static func detectSingleEdgeResize(original: CGRect, new: CGRect, tolerance: CGFloat = 0.5) -> TileEdge? {
        let deltaLeft = new.minX - original.minX
        let deltaRight = new.maxX - original.maxX
        let deltaTop = new.minY - original.minY
        let deltaBottom = new.maxY - original.maxY

        let movedHorizontalEdges = (abs(deltaLeft) > tolerance ? 1 : 0) + (abs(deltaRight) > tolerance ? 1 : 0)
        let movedVerticalEdges = (abs(deltaTop) > tolerance ? 1 : 0) + (abs(deltaBottom) > tolerance ? 1 : 0)

        if movedHorizontalEdges == 1 && movedVerticalEdges == 0 {
            return abs(deltaLeft) > tolerance ? .left : .right
        }
        if movedHorizontalEdges == 0 && movedVerticalEdges == 1 {
            return abs(deltaTop) > tolerance ? .top : .bottom
        }
        return nil
    }

    private static func overlapLength(aMin: CGFloat, aMax: CGFloat, bMin: CGFloat, bMax: CGFloat) -> CGFloat {
        return min(aMax, bMax) - max(aMin, bMin)
    }

    private static func clampDeltaForTile(_ delta: CGFloat, edge: TileEdge, originalRect: CGRect) -> CGFloat {
        var result = delta
        switch edge {
        case .left:
            if result > 0 {
                let allowance = max(0, originalRect.width - minTileSize)
                result = min(result, allowance)
            }
        case .right:
            if result < 0 {
                let allowance = min(0, minTileSize - originalRect.width)
                result = max(result, allowance)
            }
        case .top:
            if result > 0 {
                let allowance = max(0, originalRect.height - minTileSize)
                result = min(result, allowance)
            }
        case .bottom:
            if result < 0 {
                let allowance = min(0, minTileSize - originalRect.height)
                result = max(result, allowance)
            }
        }
        return result
    }

    private static func clampDeltaForNeighbors(_ delta: CGFloat, edge: TileEdge, neighbors: [NeighborInfo]) -> CGFloat {
        var result = delta
        switch edge {
        case .left:
            if result < 0 {
                let minAllowed = neighbors
                    .map { min(0, minTileSize - $0.rect.width) }
                    .max() ?? 0
                result = max(result, minAllowed)
            }
        case .right:
            if result > 0 {
                let maxAllowed = neighbors
                    .map { max(0, $0.rect.width - minTileSize) }
                    .min() ?? 0
                result = min(result, maxAllowed)
            }
        case .top:
            if result < 0 {
                let minAllowed = neighbors
                    .map { min(0, minTileSize - $0.rect.height) }
                    .max() ?? 0
                result = max(result, minAllowed)
            }
        case .bottom:
            if result > 0 {
                let maxAllowed = neighbors
                    .map { max(0, $0.rect.height - minTileSize) }
                    .min() ?? 0
                result = min(result, maxAllowed)
            }
        }
        return result
    }

    private static func neighborAwareRectAdjustment(
        tile: Tile,
        originalRect: CGRect,
        snappedRect: CGRect,
        tiles: [Tile],
        monitor: Monitor,
        menuBarHeight: CGFloat,
        allowedNeighborIDs: Set<UUID>?
    ) -> (CGRect, [NeighborInfo]) {
        guard let allowedNeighborIDs, !allowedNeighborIDs.isEmpty else {
            return (snappedRect, [])
        }

        guard let edge = detectSingleEdgeResize(original: originalRect, new: snappedRect) else {
            return (snappedRect, [])
        }

        let delta: CGFloat
        switch edge {
        case .left:
            delta = snappedRect.minX - originalRect.minX
        case .right:
            delta = snappedRect.maxX - originalRect.maxX
        case .top:
            delta = snappedRect.minY - originalRect.minY
        case .bottom:
            delta = snappedRect.maxY - originalRect.maxY
        }

        if abs(delta) < 0.01 {
            return (snappedRect, [])
        }

        let neighbors: [NeighborInfo] = tiles.compactMap { candidate in
            guard candidate.id != tile.id else { return nil }
            guard allowedNeighborIDs.contains(candidate.id) else { return nil }
            let rect = viewRect(for: candidate, monitor: monitor, menuBarHeight: menuBarHeight)
            switch edge {
            case .left:
                guard abs(rect.maxX - originalRect.minX) <= adjacencyTolerance else { return nil }
                let overlap = overlapLength(aMin: rect.minY, aMax: rect.maxY, bMin: originalRect.minY, bMax: originalRect.maxY)
                return overlap >= overlapThreshold ? (candidate, rect) : nil
            case .right:
                guard abs(rect.minX - originalRect.maxX) <= adjacencyTolerance else { return nil }
                let overlap = overlapLength(aMin: rect.minY, aMax: rect.maxY, bMin: originalRect.minY, bMax: originalRect.maxY)
                return overlap >= overlapThreshold ? (candidate, rect) : nil
            case .top:
                guard abs(rect.maxY - originalRect.minY) <= adjacencyTolerance else { return nil }
                let overlap = overlapLength(aMin: rect.minX, aMax: rect.maxX, bMin: originalRect.minX, bMax: originalRect.maxX)
                return overlap >= overlapThreshold ? (candidate, rect) : nil
            case .bottom:
                guard abs(rect.minY - originalRect.maxY) <= adjacencyTolerance else { return nil }
                let overlap = overlapLength(aMin: rect.minX, aMax: rect.maxX, bMin: originalRect.minX, bMax: originalRect.maxX)
                return overlap >= overlapThreshold ? (candidate, rect) : nil
            }
        }

        guard !neighbors.isEmpty else {
            return (snappedRect, [])
        }

        var finalDelta = clampDeltaForTile(delta, edge: edge, originalRect: originalRect)
        finalDelta = clampDeltaForNeighbors(finalDelta, edge: edge, neighbors: neighbors)

        if abs(finalDelta) < 0.01 {
            return (originalRect, [])
        }

        var adjustedRect = snappedRect
        switch edge {
        case .left:
            adjustedRect.origin.x = originalRect.minX + finalDelta
            adjustedRect.size.width = originalRect.width - finalDelta
        case .right:
            adjustedRect.origin.x = originalRect.minX
            adjustedRect.size.width = originalRect.width + finalDelta
        case .top:
            adjustedRect.origin.y = originalRect.minY + finalDelta
            adjustedRect.size.height = originalRect.height - finalDelta
        case .bottom:
            adjustedRect.origin.y = originalRect.minY
            adjustedRect.size.height = originalRect.height + finalDelta
        }

        let neighborRects: [NeighborInfo] = neighbors.map { neighbor in
            var rect = neighbor.rect
            switch edge {
            case .left:
                rect.size.width += finalDelta
            case .right:
                rect.origin.x += finalDelta
                rect.size.width -= finalDelta
            case .top:
                rect.size.height += finalDelta
            case .bottom:
                rect.origin.y += finalDelta
                rect.size.height -= finalDelta
            }
            return (neighbor.tile, rect)
        }

        return (adjustedRect, neighborRects)
    }

    static func updateTilePositionWithController(tile: Tile,
                                                 newStart: CGPoint,
                                                 newEnd: CGPoint,
                                                 windowController: ProfileEditorViewController,
                                                 currentMonitor: Monitor?,
                                                 linkedNeighborIDs: Set<UUID>? = nil,
                                                 disableSnapping: Bool = false) {
        guard let profile = windowController.updatedProfile,
              let currentMonitor = currentMonitor else { return }

        // Compute snapping in view coordinates
        let menuBarHeight = windowController.getMenuBarHeight(for: currentMonitor)
        let originalRect = viewRect(for: tile, monitor: currentMonitor, menuBarHeight: menuBarHeight)
        let proposedRect = CGRect(
            x: min(newStart.x, newEnd.x),
            y: min(newStart.y, newEnd.y),
            width: abs(newEnd.x - newStart.x),
            height: abs(newEnd.y - newStart.y)
        )
        let (snappedStart, snappedEnd) = applySnappingToRect(
            original: originalRect,
            proposed: proposedRect,
            currentTile: tile,
            profile: profile,
            monitor: currentMonitor,
            menuBarHeight: menuBarHeight,
            shouldSnap: !disableSnapping
        )

        let snappedRect = CGRect(
            x: min(snappedStart.x, snappedEnd.x),
            y: min(snappedStart.y, snappedEnd.y),
            width: abs(snappedEnd.x - snappedStart.x),
            height: abs(snappedEnd.y - snappedStart.y)
        )

        let tilesOnMonitor = profile.monitors.first(where: { $0.device == currentMonitor.device })?.tiles ?? []
        let (finalRect, neighborUpdates) = neighborAwareRectAdjustment(
            tile: tile,
            originalRect: originalRect,
            snappedRect: snappedRect,
            tiles: tilesOnMonitor,
            monitor: currentMonitor,
            menuBarHeight: menuBarHeight,
            allowedNeighborIDs: linkedNeighborIDs
        )

        var updatedProfile = profile
        guard let monitorIndex = updatedProfile.monitors.firstIndex(where: { $0.device == currentMonitor.device }),
              let tileIndex = updatedProfile.monitors[monitorIndex].tiles.firstIndex(where: { $0.id == tile.id }) else {
            return
        }

        func applyRect(_ rect: CGRect, to tile: inout Tile) {
            let normalized = rect.standardized
            tile.startX = Double(normalized.minX)
            tile.startY = Double(normalized.minY)
            tile.endX = Double(normalized.maxX)
            tile.endY = Double(normalized.maxY)
            tile.size = "\(Int(normalized.width))×\(Int(normalized.height))"
        }

        var updatedTile = tile
        let clampedFinalRect = clampRectToMonitor(finalRect, monitor: currentMonitor, menuBarHeight: menuBarHeight)
        applyRect(clampedFinalRect, to: &updatedTile)
        updatedProfile.monitors[monitorIndex].tiles[tileIndex] = updatedTile

        for neighbor in neighborUpdates {
            guard let neighborIndex = updatedProfile.monitors[monitorIndex].tiles.firstIndex(where: { $0.id == neighbor.tile.id }) else { continue }
            var neighborTile = updatedProfile.monitors[monitorIndex].tiles[neighborIndex]
            let clampedNeighborRect = clampRectToMonitor(neighbor.rect, monitor: currentMonitor, menuBarHeight: menuBarHeight)
            applyRect(clampedNeighborRect, to: &neighborTile)
            updatedProfile.monitors[monitorIndex].tiles[neighborIndex] = neighborTile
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
                onTileUpdate: { tile, newStart, newEnd, linkedIDs, disableSnapping in
                    updateTilePositionWithController(
                        tile: tile,
                        newStart: newStart,
                        newEnd: newEnd,
                        windowController: windowController,
                        currentMonitor: currentMonitor,
                        linkedNeighborIDs: linkedIDs,
                        disableSnapping: disableSnapping
                    )
                },
                onTileDelete: { tile, monitor in
                    deleteTileWithController(
                        tile: tile,
                        from: monitor,
                        windowController: windowController
                    )
                },
                onTileDuplicate: { tile, monitor in
                    // Duplicate and persist through the controller
                    guard let profile = windowController.updatedProfile else { return }
                    let updated = duplicateTile(tile: tile, on: monitor, in: profile)
                    windowController.updateProfile(updated)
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
    ///   - cursorPosition: Current cursor (monitor-local) position.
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
        // Build geometry cache (core = exact tile bounds, soft = expanded hover zone)
        struct TileGeom { let tile: Tile; let core: CGRect; let soft: CGRect }
        let geoms: [TileGeom] = tiles.map { tile in
            let rect = CGRect(
                x: tile.startX,
                y: tile.startY,
                width: tile.endX - tile.startX,
                height: tile.endY - tile.startY
            )
            return TileGeom(
                tile: tile,
                core: rect,
                soft: rect.insetBy(dx: -softEdge, dy: -softEdge)
            )
        }

        // Collect hits (first precise core hits, if none then soft hits)
        let coreHits = geoms.filter { $0.core.contains(cursorPosition) }
        let softHits: [TileGeom] = coreHits.isEmpty ? geoms.filter { $0.soft.contains(cursorPosition) } : []

        // Determine strongest candidate (highest zIndex) among current hits
        let bestCandidate: TileGeom? = {
            if !coreHits.isEmpty { return coreHits.max(by: { $0.tile.zIndex < $1.tile.zIndex }) }
            if !softHits.isEmpty { return softHits.max(by: { $0.tile.zIndex < $1.tile.zIndex }) }
            return nil
        }()

        // Hysteresis / stickiness logic:
        // If previous tile is still within its sticky ring AND **no higher zIndex tile has claimed the cursor**, keep it.
        if let prevId = previousHighlightedId,
           let prev = geoms.first(where: { $0.tile.id == prevId }) {
            let stickyRect = prev.core.insetBy(dx: -hysteresis, dy: -hysteresis)
            if stickyRect.contains(cursorPosition) {
                if let candidate = bestCandidate {
                    // Only override if candidate visually sits above previous (higher zIndex)
                    if candidate.tile.zIndex > prev.tile.zIndex { return candidate.tile }
                }
                // Keep previous (prevents flicker & unintended jumping to lower tiles)
                return prev.tile
            }
        }

        return bestCandidate?.tile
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
        // Convert the local tile rect into global screen coordinates using MonitorManager
        guard let monitorID = MonitorManager.shared.displayID(forName: monitor.device),
              let runtimeMonitor = MonitorManager.shared.monitor(withID: monitorID) else {
            // Fallback: approximate using stored frameX/frameY if runtime monitor not found
            return NSRect(
                x: CGFloat(tile.startX + monitor.frameX) - padding,
                y: CGFloat(tile.startY + monitor.frameY) - padding,
                width: CGFloat(tile.endX - tile.startX) + (padding * 2),
                height: CGFloat(tile.endY - tile.startY) + (padding * 2)
            )
        }
        let local = CGRect(x: tile.startX,
                           y: tile.startY,
                           width: tile.endX - tile.startX,
                           height: tile.endY - tile.startY)
        let global = runtimeMonitor.localToGlobal(local)
        return NSRect(x: global.origin.x - padding,
                      y: global.origin.y - padding,
                      width: global.size.width + (padding * 2),
                      height: global.size.height + (padding * 2))
    }

    /// Calculate an overlay rect in AppKit screen coordinates (bottom-left origin) to match EditorView highlight.
    /// This avoids top-left/bottom-left mismatches by using NSScreen.frame directly.
    static func calculateOverlayRectAppKit(for tile: Tile, on monitor: Monitor, padding: CGFloat = 0.0) -> NSRect {
        // Prefer NSScreen by localizedName to obtain AppKit global frame (bottom-left origin)
        if let screen = NSScreen.screens.first(where: { $0.localizedName == monitor.device }) {
            let frame = screen.frame // bottom-left origin in points
            let menuBarHeight = getMacOsTaskbarHeight(forMonitor: screen.localizedName)
            let localWidth = CGFloat(tile.endX - tile.startX)
            let localHeight = CGFloat(tile.endY - tile.startY)
            let localX = CGFloat(tile.startX)
            let localYTop = CGFloat(tile.startY)
            // Tiles are defined in a coordinate system where Y=0 is the top of the VISIBLE area (below the menu bar).
            // Convert to AppKit bottom-left coordinates by subtracting from the visible height (frame.height - menuBarHeight).
            let visibleHeight = frame.height - menuBarHeight
            let localYBottom = visibleHeight - (localYTop + localHeight)
            let x = frame.origin.x + localX - padding
            let y = frame.origin.y + localYBottom - padding
            return NSRect(x: x,
                          y: y,
                          width: localWidth + (padding * 2),
                          height: localHeight + (padding * 2))
        }
        // Fallback to previous behavior (may exhibit vertical offset on some setups)
        return calculateOverlayRect(for: tile, monitor: monitor, padding: padding)
    }

    /// Set AX window frame using a tile defined in monitor-local coordinates.
    /// Requires a runtime monitor to convert to global coordinates.
    static func setWindowFrame(window: AXUIElement, tile: Tile, on monitorName: String) -> (positionSuccess: Bool, sizeSuccess: Bool) {
        let rectLocal = CGRect(x: tile.startX, y: tile.startY, width: tile.endX - tile.startX, height: tile.endY - tile.startY)
        var globalRect = rectLocal
        if let monitorID = MonitorManager.shared.displayID(forName: monitorName),
           let runtimeMonitor = MonitorManager.shared.monitor(withID: monitorID) {
            globalRect = runtimeMonitor.localToGlobal(rectLocal)
        }
    var pos = globalRect.origin
        var sizeCg = globalRect.size
        let axPos = AXValueCreate(.cgPoint, &pos)!
        let axSize = AXValueCreate(.cgSize, &sizeCg)!
        let posResult = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, axPos)
        let sizeResult = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, axSize)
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

// MARK: - Live Move Snapping (used during drag in editor)
extension TileUtils {
    /// Snap a moved (not resized) rect while dragging for immediate visual feedback.
    /// Only considers translation; size is preserved.
    static func snapMovedRect(original: CGRect,
                              proposed: CGRect,
                              otherRects: [CGRect],
                              monitor: Monitor) -> CGRect {
        var snapped = proposed
        let monitorWidth = CGFloat(monitor.totalWidth)
        let monitorHeight = CGFloat(monitor.totalHeight)

        let horizontalTargets = ([CGFloat(0), monitorWidth] + otherRects.flatMap { [$0.minX, $0.maxX] }).uniqueSorted()
        let verticalTargets = ([CGFloat(0), monitorHeight] + otherRects.flatMap { [$0.minY, $0.maxY] }).uniqueSorted()

        func snapEdge(current: CGFloat, targets: [CGFloat]) -> CGFloat? {
            guard let nearest = targets.min(by: { abs($0 - current) < abs($1 - current) }), abs(nearest - current) <= snapThreshold else { return nil }
            return nearest
        }

        // Horizontal: choose snapping based on which edge is closer overall (left vs right)
        let left = snapped.minX
        let right = snapped.maxX
        let snappedLeft = snapEdge(current: left, targets: horizontalTargets)
        let snappedRight = snapEdge(current: right, targets: horizontalTargets)
        if let sLeft = snappedLeft, let sRight = snappedRight {
            // If both available pick the smaller translation magnitude
            let dLeft = sLeft - left
            let dRight = sRight - right
            if abs(dLeft) < abs(dRight) {
                snapped.origin.x += dLeft
            } else {
                snapped.origin.x += dRight
            }
        } else if let sLeft = snappedLeft {
            snapped.origin.x += (sLeft - left)
        } else if let sRight = snappedRight {
            snapped.origin.x += (sRight - right)
        }

        // Vertical
        let top = snapped.minY
        let bottom = snapped.maxY
        let snappedTop = snapEdge(current: top, targets: verticalTargets)
        let snappedBottom = snapEdge(current: bottom, targets: verticalTargets)
        if let sTop = snappedTop, let sBottom = snappedBottom {
            let dTop = sTop - top
            let dBottom = sBottom - bottom
            if abs(dTop) < abs(dBottom) {
                snapped.origin.y += dTop
            } else {
                snapped.origin.y += dBottom
            }
        } else if let sTop = snappedTop {
            snapped.origin.y += (sTop - top)
        } else if let sBottom = snappedBottom {
            snapped.origin.y += (sBottom - bottom)
        }

        // Clamp to bounds
        if snapped.minX < 0 { snapped.origin.x = 0 }
        if snapped.minY < 0 { snapped.origin.y = 0 }
        if snapped.maxX > monitorWidth { snapped.origin.x = monitorWidth - snapped.width }
        if snapped.maxY > monitorHeight { snapped.origin.y = monitorHeight - snapped.height }
        return snapped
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

// MARK: - Utility Extensions
private extension Array where Element == CGFloat {
    func uniqueSorted() -> [CGFloat] { Array(Set(self)).sorted() }
}
