// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

struct TilePreviewView: View {
    let startPoint: CGPoint
    let currentPoint: CGPoint
    let isUndersized: Bool
    let isPreview: Bool
    let isOverlayMode: Bool
    let zIndex: Int
    let isHighlighted: Bool
    let tileId: UUID? // Used to lock highlight during active manipulation
    // Snapping context
    var monitor: Monitor?
    var menuBarHeight: CGFloat = 0
    var allTiles: [Tile] = []
    var onPositionChanged: ((CGPoint, CGPoint, Set<UUID>?, Bool) -> Void)?
    var onDelete: (() -> Void)?
    var onDuplicate: (() -> Void)?

    @State private var dragOffset: CGSize = .zero
    @State private var resizeOffset: CGSize = .zero
    @State private var isResizing: Bool = false
    @State private var isDeletionActive = false
    @State private var opacity: Double = 1.0
    @State private var isCommandKeyPressed = CommandKeyTracker.shared.isCommandPressed
    @State private var fillProgress: CGFloat = 0
    @State private var deleteTimer: Timer?

    // Snap guideline state
    @State private var activeGuidelines: [SnapGuide] = []

    // Add these properties
    @State private var isPerformingGesture: Bool = false
    @State private var isInDrawingOperation: Bool = false
    @State private var activeEdge: EdgeResizeHandle.Edge?
    @State private var linkedNeighborIDs: Set<UUID> = []
    @ObservedObject private var commandTracker = CommandKeyTracker.shared

    // External (injected) fill opacity for overlay mode tile highlight
    private let tileFillOpacity: Double?

    // Observe accent color changes so highlight/strokes update immediately
    @ObservedObject private var colorStore = ColorStore.shared

    private var rect: CGRect {
        TileUtils.calculateTileRect(start: startPoint, end: currentPoint)
    }

    init(
        startPoint: CGPoint,
        currentPoint: CGPoint,
        isUndersized: Bool = false,
        isPreview: Bool = true,
        isOverlayMode: Bool = false,
        zIndex: Int = 0,
        isHighlighted: Bool = false,
        tileId: UUID? = nil,
        monitor: Monitor? = nil,
        menuBarHeight: CGFloat = 0,
        allTiles: [Tile] = [],
    onPositionChanged: ((CGPoint, CGPoint, Set<UUID>?, Bool) -> Void)? = nil,
        onDelete: (() -> Void)? = nil,
        onDuplicate: (() -> Void)? = nil,
        tileFillOpacity: Double? = nil
    ) {
        self.startPoint = startPoint
        self.currentPoint = currentPoint
        self.isUndersized = isUndersized
        self.isPreview = isPreview
        self.isOverlayMode = isOverlayMode
        self.zIndex = zIndex
        self.isHighlighted = isHighlighted
    self.tileId = tileId
    self.monitor = monitor
    self.menuBarHeight = menuBarHeight
    self.allTiles = allTiles
    self.onPositionChanged = onPositionChanged
    self.onDelete = onDelete
    self.onDuplicate = onDuplicate
    self.tileFillOpacity = tileFillOpacity

        // Remove the drawing mode setup from initializer to avoid view update errors
    }

    private func clampDragOffset(_ proposedOffset: CGSize, windowFrame: CGRect) -> CGSize {
        let bounds = effectiveBounds(for: windowFrame)
        let proposedRect = rect.offsetBy(dx: proposedOffset.width, dy: proposedOffset.height)

        var clampedOffset = proposedOffset

        if proposedRect.minX < 0 {
            clampedOffset.width = -rect.minX
        }

        if proposedRect.maxX > bounds.width {
            clampedOffset.width = bounds.width - rect.maxX
        }

        if proposedRect.minY < 0 {
            clampedOffset.height = -rect.minY
        }

        if proposedRect.maxY > bounds.height {
            clampedOffset.height = bounds.height - rect.maxY
        }

        return clampedOffset
    }

    private func effectiveBounds(for windowFrame: CGRect) -> CGSize {
        let frameWidth = max(windowFrame.width, 0)
        let frameHeight = max(windowFrame.height, 0)

        guard let monitor else {
            return CGSize(width: frameWidth, height: frameHeight)
        }

        let monitorWidth = max(0, CGFloat(monitor.totalWidth))
        let visibleHeight = max(0, CGFloat(monitor.totalHeight) - menuBarHeight)

        let boundedWidth = monitorWidth > 0 ? min(frameWidth, monitorWidth) : frameWidth
        let boundedHeightInput = visibleHeight > 0 ? min(frameHeight, visibleHeight) : frameHeight
        let boundedHeight = max(0, boundedHeightInput)

        return CGSize(width: max(0, boundedWidth), height: boundedHeight)
    }

    private func handleResize(from corner: ResizeHandle.Corner, location: CGPoint, windowFrame: CGRect) {
        guard !isPreview else { return }

        WindowObserver.shared.enableDrawingMode(true)
        isInDrawingOperation = true

        var newStart = CGPoint(x: startPoint.x + dragOffset.width, y: startPoint.y + dragOffset.height)
        var newEnd = CGPoint(x: currentPoint.x + dragOffset.width, y: currentPoint.y + dragOffset.height)

        let bounds = effectiveBounds(for: windowFrame)
        let localPoint = convertToViewSpace(location, windowFrame: windowFrame)
        let minWidth: CGFloat = 150
        let minHeight: CGFloat = 150

        switch corner {
        case .topLeft:
            let maxX = max(0, min(newEnd.x - minWidth, bounds.width))
            let maxY = max(0, min(newEnd.y - minHeight, bounds.height))
            newStart.x = min(max(localPoint.x, 0), maxX)
            newStart.y = min(max(localPoint.y, 0), maxY)
        case .topRight:
            let minX = min(bounds.width, newStart.x + minWidth)
            let maxY = max(0, min(newEnd.y - minHeight, bounds.height))
            newEnd.x = max(min(localPoint.x, bounds.width), minX)
            newStart.y = min(max(localPoint.y, 0), maxY)
        case .bottomLeft:
            let maxX = max(0, min(newEnd.x - minWidth, bounds.width))
            let minY = min(bounds.height, newStart.y + minHeight)
            newStart.x = min(max(localPoint.x, 0), maxX)
            newEnd.y = max(min(localPoint.y, bounds.height), minY)
        case .bottomRight:
            let minX = min(bounds.width, newStart.x + minWidth)
            let minY = min(bounds.height, newStart.y + minHeight)
            newEnd.x = max(min(localPoint.x, bounds.width), minX)
            newEnd.y = max(min(localPoint.y, bounds.height), minY)
        }

        applyLiveResizeSnapping(newStart: &newStart, newEnd: &newEnd)

        onPositionChanged?(newStart, newEnd, nil, isCommandKeyPressed)
    }

    private func handleResizeEdge(edge: EdgeResizeHandle.Edge, location: CGPoint, windowFrame: CGRect) {
        guard !isPreview else { return }

        WindowObserver.shared.enableDrawingMode(true)
        isInDrawingOperation = true

        var newStart = CGPoint(x: startPoint.x + dragOffset.width, y: startPoint.y + dragOffset.height)
        var newEnd = CGPoint(x: currentPoint.x + dragOffset.width, y: currentPoint.y + dragOffset.height)

        let bounds = effectiveBounds(for: windowFrame)
        let localPoint = convertToViewSpace(location, windowFrame: windowFrame)
        let minWidth: CGFloat = 150
        let minHeight: CGFloat = 150

        switch edge {
        case .top:
            let maxYForTop = max(0, min(newEnd.y - minHeight, bounds.height))
            newStart.y = min(max(localPoint.y, 0), maxYForTop)
        case .bottom:
            let minYForBottom = min(bounds.height, newStart.y + minHeight)
            let proposedY = max(localPoint.y, minYForBottom)
            newEnd.y = min(proposedY, bounds.height)
        case .left:
            let maxXForLeft = max(0, min(newEnd.x - minWidth, bounds.width))
            newStart.x = min(max(localPoint.x, 0), maxXForLeft)
        case .right:
            let minXForRight = min(bounds.width, newStart.x + minWidth)
            let proposedX = max(localPoint.x, minXForRight)
            newEnd.x = min(proposedX, bounds.width)
        }

        let currentRect = rect.offsetBy(dx: dragOffset.width, dy: dragOffset.height)
        let pointerInView = localPoint

        let isCommandHeld = NSEvent.modifierFlags.contains(.command)
        commandTracker.setPressed(isCommandHeld)

        if activeEdge == nil {
            // Only link neighbors when the drag originates on a shared edge span.
            activeEdge = edge
            linkedNeighborIDs = isCommandHeld ? [] : determineLinkedNeighborIDs(edge: edge, pointerInView: pointerInView, currentRect: currentRect)
        } else if isCommandHeld {
            linkedNeighborIDs.removeAll()
        } else if linkedNeighborIDs.isEmpty {
            linkedNeighborIDs = determineLinkedNeighborIDs(edge: edge, pointerInView: pointerInView, currentRect: currentRect)
        }

        applyLiveResizeSnapping(newStart: &newStart, newEnd: &newEnd)

    onPositionChanged?(newStart, newEnd, linkedNeighborIDs.isEmpty ? nil : linkedNeighborIDs, isCommandKeyPressed)
    }

    private func convertToViewSpace(_ globalPoint: CGPoint, windowFrame: CGRect) -> CGPoint {
        let bounds = effectiveBounds(for: windowFrame)
        let localX = globalPoint.x - windowFrame.origin.x
        let localY = globalPoint.y - windowFrame.origin.y

        return CGPoint(
            x: min(max(localX, 0), bounds.width),
            y: min(max(localY, 0), bounds.height)
        )
    }

    private func determineLinkedNeighborIDs(edge: EdgeResizeHandle.Edge, pointerInView: CGPoint, currentRect: CGRect) -> Set<UUID> {
        guard let monitor = monitor, let currentTileId = tileId else { return [] }
        let edgeTolerance: CGFloat = 18
        let overlapPadding: CGFloat = 6
        var matches: Set<UUID> = []

        for candidate in allTiles where candidate.id != currentTileId {
            let neighborRect = TileUtils.viewRect(for: candidate, monitor: monitor, menuBarHeight: menuBarHeight)
            switch edge {
            case .left:
                guard abs(neighborRect.maxX - currentRect.minX) <= TileUtils.adjacencyTolerance else { continue }
                let overlapMin = max(currentRect.minY, neighborRect.minY)
                let overlapMax = min(currentRect.maxY, neighborRect.maxY)
                guard overlapMax - overlapMin >= TileUtils.overlapThreshold else { continue }
                guard pointerInView.y >= overlapMin - overlapPadding, pointerInView.y <= overlapMax + overlapPadding else { continue }
                guard abs(pointerInView.x - currentRect.minX) <= edgeTolerance else { continue }
                matches.insert(candidate.id)
            case .right:
                guard abs(neighborRect.minX - currentRect.maxX) <= TileUtils.adjacencyTolerance else { continue }
                let overlapMin = max(currentRect.minY, neighborRect.minY)
                let overlapMax = min(currentRect.maxY, neighborRect.maxY)
                guard overlapMax - overlapMin >= TileUtils.overlapThreshold else { continue }
                guard pointerInView.y >= overlapMin - overlapPadding, pointerInView.y <= overlapMax + overlapPadding else { continue }
                guard abs(pointerInView.x - currentRect.maxX) <= edgeTolerance else { continue }
                matches.insert(candidate.id)
            case .top:
                guard abs(neighborRect.maxY - currentRect.minY) <= TileUtils.adjacencyTolerance else { continue }
                let overlapMin = max(currentRect.minX, neighborRect.minX)
                let overlapMax = min(currentRect.maxX, neighborRect.maxX)
                guard overlapMax - overlapMin >= TileUtils.overlapThreshold else { continue }
                guard pointerInView.x >= overlapMin - overlapPadding, pointerInView.x <= overlapMax + overlapPadding else { continue }
                guard abs(pointerInView.y - currentRect.minY) <= edgeTolerance else { continue }
                matches.insert(candidate.id)
            case .bottom:
                guard abs(neighborRect.minY - currentRect.maxY) <= TileUtils.adjacencyTolerance else { continue }
                let overlapMin = max(currentRect.minX, neighborRect.minX)
                let overlapMax = min(currentRect.maxX, neighborRect.maxX)
                guard overlapMax - overlapMin >= TileUtils.overlapThreshold else { continue }
                guard pointerInView.x >= overlapMin - overlapPadding, pointerInView.x <= overlapMax + overlapPadding else { continue }
                guard abs(pointerInView.y - currentRect.maxY) <= edgeTolerance else { continue }
                matches.insert(candidate.id)
            }
        }

        return matches
    }

    private var shouldShowSoloResizeIndicator: Bool {
        isCommandKeyPressed && isHighlighted && !isPreview && !isOverlayMode
    }

    @ViewBuilder
    private func deleteButton(color: Color) -> some View {
        ZStack {
            if isDeletionActive {
                Circle()
                    .stroke(Color.gray.opacity(0.4), lineWidth: 1.5)
                    .frame(width: 12, height: 12)
                    .padding(.top, 0)
                    .padding(.bottom, 2)
                    .padding(.leading, 2)

                Circle()
                    .trim(from: 0, to: fillProgress)
                    .stroke(Theme.dangerColor, lineWidth: 1.5)
                    .frame(width: 12, height: 12)
                    .rotationEffect(.degrees(-90))
                    .padding(.top, 0)
                    .padding(.bottom, 2)
                    .padding(.leading, 2)

            } else {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(isCommandKeyPressed ? Theme.dangerColor : color)
                    .onHoverShowPointer()
            }
        }
        .contentShape(Rectangle())
        // Instant delete with Command key
        .onTapGesture {
            if isCommandKeyPressed {
                onDelete?()
            }
        }
        // Press-and-hold progress (mouse down starts, mouse up cancels)
        .onLongPressGesture(minimumDuration: 30, maximumDistance: 100, pressing: { pressing in
            if pressing {
                if !isCommandKeyPressed && !isDeletionActive {
                    isDeletionActive = true
                    startDeletionTimer()
                }
            } else {
                // Mouse released before completion
                if isDeletionActive { cancelDeletion() }
            }
        }, perform: {})
        .help(isCommandKeyPressed ? "Click to delete instantly" : "Hold for 2 seconds to delete or hold ⌘ to delete instantly")
    }

    private func startDeletionTimer() {
        fillProgress = 0
        deleteTimer?.invalidate()
        deleteTimer = Timer(timeInterval: 0.02, repeats: true) { [self] timer in
            DispatchQueue.main.async {
                fillProgress += 0.01
                if fillProgress >= 1.0 {
                    timer.invalidate()
                    onDelete?()
                    isDeletionActive = false
                    fillProgress = 0
                }
            }
        }
        RunLoop.main.add(deleteTimer!, forMode: .common)
    }

    // Custom, wider drag handle glyph for better visual balance and affordance
    private struct DragHandleGlyph: View {
        var color: Color
        var width: CGFloat = 22
        var height: CGFloat = 12
        var barThickness: CGFloat = 2
        var body: some View {
            VStack(spacing: 2) {
                Capsule().fill(color).frame(width: width, height: barThickness)
                Capsule().fill(color).frame(width: width, height: barThickness)
                Capsule().fill(color).frame(width: width, height: barThickness)
            }
            .frame(width: width, height: height)
        }
    }

    private func cancelDeletion() {
        deleteTimer?.invalidate()
        deleteTimer = nil
        isDeletionActive = false
        fillProgress = 0
    }

    private func handleDrag(value: DragGesture.Value) -> CGPoint {
        if let m = monitor {
            let constrainedX = max(0, min(value.location.x, CGFloat(m.totalWidth)))
            let constrainedY = max(0, min(value.location.y, CGFloat(m.totalHeight)))
            return CGPoint(x: constrainedX, y: constrainedY)
        }
        return value.location
    }

    @ViewBuilder
    private func dimensionsView(rect: CGRect) -> some View {
        let width = Int(rect.width)
        let height = Int(rect.height)
        let isWidthMinimum = width <= 150
        let isHeightMinimum = height <= 150

        if isWidthMinimum && isHeightMinimum {
            Image(systemName: "exclamationmark.square")
                .font(.system(size: 50, weight: .bold))
                .foregroundColor(Theme.dangerColor)
                .frame(width: 50, height: 50)
                .position(x: rect.width / 2, y: rect.height / 2)
        } else {
            Text(attributedDimensions(width: width, height: height,
                                    isWidthMinimum: isWidthMinimum,
                                    isHeightMinimum: isHeightMinimum))
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(textColor)
        }
    }

    private func attributedDimensions(width: Int, height: Int,
                                    isWidthMinimum: Bool, isHeightMinimum: Bool) -> AttributedString {
        var result = AttributedString("")

        // Width
        var widthStr = AttributedString("\(width)")
        widthStr.foregroundColor = isWidthMinimum ? Theme.dangerColor : textColor
        result += widthStr

        // × symbol
        result += AttributedString("×")

        // Height
        var heightStr = AttributedString("\(height)")
        heightStr.foregroundColor = isHeightMinimum ? Theme.dangerColor : textColor
        result += heightStr

        // Aspect ratio
        result += AttributedString(" (\(getAspectRatio(width: CGFloat(width), height: CGFloat(height))))")

        return result
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                // Background highlight (editor view only) – controlled by parent matching logic
                if !isPreview {
                    // Highlight background opacity mapping:
                    // slider=0.00 => 7.5% visibility, slider=1.00 => 100% visibility
                    Rectangle()
                        .fill(colorStore.accentColor)
                        .opacity(isHighlighted ? highlightBackgroundOpacity() : 0)
                        .animation(.easeInOut(duration: 0.12), value: isHighlighted)
                        .frame(width: rect.width, height: rect.height)
                        .position(
                            x: rect.minX + dragOffset.width + rect.width / 2,
                            y: rect.minY + dragOffset.height + rect.height / 2
                        )
                        .allowsHitTesting(false)
                }

                Path { path in
                    path.addRect(rect.offsetBy(dx: dragOffset.width, dy: dragOffset.height))
                }
                // Stroke opacity mapping:
                //  - Non-highlighted strokes: slider 0 => 5%, slider 1 => 100%
                //  - Highlighted stroke: slider 0 => 10%, slider 1 => 100%
                .stroke(strokeColor.opacity(strokeOpacity(isHighlighted: isHighlighted)), lineWidth: 4)

                // Add Z-Index display
                Text("\(zIndex)")
                    .font(.system(size: 24, weight: .bold, design: .monospaced))
                    .foregroundColor(textColor.opacity(0.8))
                    .position(
                        x: rect.minX + dragOffset.width + rect.width / 2,
                        y: rect.minY + dragOffset.height + rect.height / 2
                    )

                // Only show icons if not undersized during preview and not in overlay mode
                if !(isPreview && isUndersized) && !isOverlayMode {
                    let tileInset: CGFloat = 6 // uniform distance from stroke for top controls and bottom dimensions
                    if Int(rect.width) <= 150 && Int(rect.height) <= 150 {
                        // Only show exclamation mark when undersized
                        dimensionsView(rect: rect)
                            .offset(x: rect.minX + dragOffset.width, y: rect.minY + dragOffset.height)
                    } else {
                        // Normal layout for valid size
                        VStack(alignment: .center, spacing: 4) {
                            // Icons row
                            HStack(spacing: 10) {
                                // Duplicate button (consistent bounding box)
                                Image(systemName: "plus.square.on.square")
                                    .font(.system(size: 12, weight: .regular))
                                    .foregroundColor(textColor)
                                    .frame(width: 15, height: 15)
                                    .contentShape(Rectangle())
                                    .onHoverShowPointer()
                                    .onTapGesture { onDuplicate?() }
                                // Wider custom drag handle glyph
                                DragHandleGlyph(color: textColor, width: 19, height: 9, barThickness: 2)
                                    .frame(width: 19, height: 15)
                                    .contentShape(Rectangle())
                                    .gesture(
                                        DragGesture(minimumDistance: 1, coordinateSpace: .global)
                                            .onChanged { value in
                                                NSCursor.closedHand.set()
                                                if !isPerformingGesture { // begin drag operation
                                                    startGesture()
                                                }
                                                let delta = CGSize(
                                                    width: value.location.x - value.startLocation.x,
                                                    height: value.location.y - value.startLocation.y
                                                )
                                                let commandActive = NSEvent.modifierFlags.contains(.command)
                                                commandTracker.setPressed(commandActive)
                                                var clamped = clampDragOffset(delta, windowFrame: geometry.frame(in: .global))

                                                // Live snapping (move only). Convert to proposed rect in view coords.
                                                if let monitor = monitor {
                                                    if commandActive {
                                                        activeGuidelines.removeAll()
                                                    } else {
                                                        let originalRect = rect
                                                        let proposed = originalRect.offsetBy(dx: clamped.width, dy: clamped.height)
                                                        let otherRects = allTiles.filter { $0.id != tileId }.map { TileUtils.viewRect(for: $0, monitor: monitor, menuBarHeight: menuBarHeight) }
                                                        let snapped = TileUtils.snapMovedRect(original: originalRect, proposed: proposed, otherRects: otherRects, monitor: monitor)
                                                        // Replace offset with snapped delta
                                                        clamped.width = snapped.minX - originalRect.minX
                                                        clamped.height = snapped.minY - originalRect.minY
                                                        // Store guideline info
                                                        updateGuidelines(snapped: snapped, original: proposed, otherRects: otherRects, monitor: monitor)
                                                    }
                                                }
                                                dragOffset = clamped
                                            }
                                            .onEnded { _ in
                                                NSCursor.openHand.set()
                                                let commandActive = NSEvent.modifierFlags.contains(.command)
                                                commandTracker.setPressed(commandActive)
                                                if dragOffset != .zero {
                                                    let newStart = CGPoint(
                                                        x: startPoint.x + dragOffset.width,
                                                        y: startPoint.y + dragOffset.height
                                                    )
                                                    let newEnd = CGPoint(
                                                        x: currentPoint.x + dragOffset.width,
                                                        y: currentPoint.y + dragOffset.height
                                                    )
                                                    onPositionChanged?(newStart, newEnd, nil, commandActive)
                                                }
                                                dragOffset = .zero
                                                activeGuidelines.removeAll()
                                                endGesture() // release highlight lock
                                            }
                                    )
                                    .onHover { isHovered in
                                        if isHovered {
                                            NSCursor.openHand.set()
                                        } else {
                                            NSCursor.arrow.set()
                                        }
                                    }

                                if !isPreview {
                                    deleteButton(color: textColor)
                                        .frame(width: 15, height: 15)
                                        .contentShape(Rectangle())
                                }
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, 11)
                            .background(
                                Capsule().fill(Color.black.opacity(0.22))
                            )
                            .overlay(
                                Capsule().stroke(textColor.opacity(0.25), lineWidth: 0.5)
                            )
                            .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                            if shouldShowSoloResizeIndicator {
                                VStack(spacing: 4) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "command")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundColor(Theme.dangerColor)
                                        Text(LocalizationService.shared.string("profile_editor.single_tile_resize"))
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(Theme.dangerColor)
                                    }
                                    Text(LocalizationService.shared.string("profile_editor.tile_guiding_inactive"))
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(Theme.dangerColor)
                                        .frame(maxWidth: .infinity)
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color.black.opacity(0.22))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(Theme.dangerColor.opacity(0.35), lineWidth: 0.5)
                                )
                                .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                                .transition(.opacity.combined(with: .scale))
                                .animation(.easeInOut(duration: 0.12), value: shouldShowSoloResizeIndicator)
                            }
                        }
                        .frame(width: rect.width) // Make VStack full width of tile
                        .offset(x: rect.minX + dragOffset.width, y: rect.minY + dragOffset.height + tileInset)

                        // Dimensions row relocated to bottom of tile with subtle background
                        ZStack(alignment: .bottom) {
                            VStack(spacing: 0) {
                                Spacer(minLength: 0)
                                dimensionsView(rect: rect)
                                    .padding(.vertical, 5)
                                    .padding(.horizontal, 11)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(Color.black.opacity(0.22))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(textColor.opacity(0.25), lineWidth: 0.5)
                                    )
                                    .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                                    .padding(.bottom, tileInset)
                            }
                        }
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX + dragOffset.width, y: rect.minY + dragOffset.height)
                    }
                }

                // Only show resize handles if not preview and not in overlay mode
                if !isPreview && !isOverlayMode {
                    ResizeHandle(color: textColor, corner: .topLeft, onResize: { pt in
                        handleResize(from: .topLeft, location: pt, windowFrame: geometry.frame(in: .global))
                    }, onStart: {
                        startGesture()
                    }, onEnd: {
                        activeGuidelines.removeAll(); endGesture()
                    })
                        .position(x: rect.minX + dragOffset.width + 8, y: rect.minY + dragOffset.height + 8)

                    ResizeHandle(color: textColor, corner: .topRight, onResize: { pt in
                        handleResize(from: .topRight, location: pt, windowFrame: geometry.frame(in: .global))
                    }, onStart: {
                        startGesture()
                    }, onEnd: {
                        activeGuidelines.removeAll(); endGesture()
                    })
                        .position(x: rect.maxX + dragOffset.width - 8, y: rect.minY + dragOffset.height + 8)

                    ResizeHandle(color: textColor, corner: .bottomLeft, onResize: { pt in
                        handleResize(from: .bottomLeft, location: pt, windowFrame: geometry.frame(in: .global))
                    }, onStart: {
                        startGesture()
                    }, onEnd: {
                        activeGuidelines.removeAll(); endGesture()
                    })
                        .position(x: rect.minX + dragOffset.width + 8, y: rect.maxY + dragOffset.height - 8)

                    ResizeHandle(color: textColor, corner: .bottomRight, onResize: { pt in
                        handleResize(from: .bottomRight, location: pt, windowFrame: geometry.frame(in: .global))
                    }, onStart: {
                        startGesture()
                    }, onEnd: {
                        activeGuidelines.removeAll(); endGesture()
                    })
                        .position(x: rect.maxX + dragOffset.width - 8, y: rect.maxY + dragOffset.height - 8)

                    // Edge handles: constrain to single axis
                    EdgeResizeHandle(color: textColor, edge: .top, length: max(0, rect.width - 40), thickness: 3, onResize: { pt in
                        handleResizeEdge(edge: .top, location: pt, windowFrame: geometry.frame(in: .global))
                    }, onStart: {
                        startGesture()
                    }, onEnd: {
                        activeGuidelines.removeAll(); activeEdge = nil; linkedNeighborIDs.removeAll(); endGesture()
                    })
                    .position(x: rect.midX + dragOffset.width, y: rect.minY + dragOffset.height)

                    EdgeResizeHandle(color: textColor, edge: .bottom, length: max(0, rect.width - 40), thickness: 3, onResize: { pt in
                        handleResizeEdge(edge: .bottom, location: pt, windowFrame: geometry.frame(in: .global))
                    }, onStart: {
                        startGesture()
                    }, onEnd: {
                        activeGuidelines.removeAll(); activeEdge = nil; linkedNeighborIDs.removeAll(); endGesture()
                    })
                    .position(x: rect.midX + dragOffset.width, y: rect.maxY + dragOffset.height)

                    EdgeResizeHandle(color: textColor, edge: .left, length: max(0, rect.height - 40), thickness: 3, onResize: { pt in
                        handleResizeEdge(edge: .left, location: pt, windowFrame: geometry.frame(in: .global))
                    }, onStart: {
                        startGesture()
                    }, onEnd: {
                        activeGuidelines.removeAll(); activeEdge = nil; linkedNeighborIDs.removeAll(); endGesture()
                    })
                    .position(x: rect.minX + dragOffset.width, y: rect.midY + dragOffset.height)

                    EdgeResizeHandle(color: textColor, edge: .right, length: max(0, rect.height - 40), thickness: 3, onResize: { pt in
                        handleResizeEdge(edge: .right, location: pt, windowFrame: geometry.frame(in: .global))
                    }, onStart: {
                        startGesture()
                    }, onEnd: {
                        activeGuidelines.removeAll(); activeEdge = nil; linkedNeighborIDs.removeAll(); endGesture()
                    })
                    .position(x: rect.maxX + dragOffset.width, y: rect.midY + dragOffset.height)
                }

                // Draw snap guidelines if any
                ForEach(activeGuidelines, id: \._id) { guide in
                    Path { path in
                        if guide.isVertical {
                            path.move(to: CGPoint(x: guide.position, y: 0))
                            path.addLine(to: CGPoint(x: guide.position, y: geometry.size.height))
                        } else {
                            path.move(to: CGPoint(x: 0, y: guide.position))
                            path.addLine(to: CGPoint(x: geometry.size.width, y: guide.position))
                        }
                    }
                    .stroke(guide.color.opacity(0.85), style: StrokeStyle(lineWidth: 1, dash: [4,4]))
                    .animation(.easeOut(duration: 0.08), value: activeGuidelines.count)
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                commandTracker.refreshFromCurrentFlags()
                // Defer drawing mode changes to avoid view update cycle
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    if isPreview {
                        WindowObserver.shared.enableDrawingMode(true)
                        isInDrawingOperation = true
                    }
                }
            }
            .onDisappear {
                // Disable drawing mode when tile preview disappears - with slight delay
                if isInDrawingOperation {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        WindowObserver.shared.enableDrawingMode(false)
                        isInDrawingOperation = false
                    }
                }
                cancelDeletion()
                if isPerformingGesture {
                    endGesture()
                }
            }
            .onChange(of: isCommandKeyPressed) { _, isPressed in
                if isPressed {
                    activeGuidelines.removeAll()
                }
            }
            .onReceive(commandTracker.$isCommandPressed) { newValue in
                if isCommandKeyPressed != newValue {
                    isCommandKeyPressed = newValue
                }
            }
        }
    }

    private func startGesture() {
        isPerformingGesture = true
        // Enable drawing mode for better responsiveness
        WindowObserver.shared.enableDrawingMode(true)
        isInDrawingOperation = true
        // Forcibly disable window observer during gesture
        WindowObserver.shared.setEnabled(false)
        activeEdge = nil
        linkedNeighborIDs.removeAll()
        if let tileId = tileId {
            // Lock highlight to this tile for the duration of the gesture
            ProfileEditorViewController.beginTileOperation(tileId: tileId)
        }
    }

    private func endGesture() {
        isPerformingGesture = false
        isInDrawingOperation = false
        // Disable drawing mode after a delay to ensure all operations complete
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            WindowObserver.shared.enableDrawingMode(false)
        }
        // Don't re-enable here - let ProfileEditorViewController handle that
        activeEdge = nil
        linkedNeighborIDs.removeAll()
        if tileId != nil {
            ProfileEditorViewController.endTileOperation()
        }
    }

    private func startDeletionAnimation() {
        isDeletionActive = true
        withAnimation(.easeInOut(duration: 1.0)) {
            opacity = 0
        }

        // Delete after animation
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            onDelete?()
        }
    }

    private var strokeColor: Color {
        if isDeletionActive {
            return Theme.dangerColor
        }
        if isPreview {
            return isUndersized ? Theme.dangerColor : colorStore.accentColor
        }
        return colorStore.accentColor
    }

    // MARK: - Opacity Mapping (Highlight Slider)
    // The highlight slider value (0..1) is provided as tileFillOpacity.
    // At 0.00 we want slight visibility: strokes 5%, highlighted stroke 10%, highlight background 7.5%.
    // At 1.00 everything should be 100% visible.
    private func sliderValue() -> Double {
        // Slider now ranges 0.05 ... 1.0 visually. Normalize to 0..1 for interpolation.
        let raw = min(max(tileFillOpacity ?? 1.0, 0.05), 1.0)
        let normalized = (raw - 0.05) / (1.0 - 0.05)
        return normalized
    }

    private func strokeOpacity(isHighlighted: Bool) -> Double {
        // In editor (non-overlay) mode keep strokes fully visible (unless deleting)
        guard isOverlayMode else { return 1.0 * opacity }
        let s = sliderValue()
        // User request: non-highlighted tile borders in overlay mode should be +5% stronger.
        // Previously: non-highlighted 5%, highlighted 10%. Now baseline becomes 10% for non-highlighted, highlighted stays 10%.
        // This keeps highlighted tiles distinct mainly via fill/background difference, while strengthening unselected outlines.
        let base: Double = isHighlighted ? 0.10 : 0.15
        // Linear interpolation from base -> 1.0
        let value = base + (1.0 - base) * s
        return value * opacity // adjust for deletion animation state
    }

    private func highlightBackgroundOpacity() -> Double {
        // Editor mode now reduces highlight by 50% for better legibility
        guard isOverlayMode else { return 0.2525 * opacity }
        let s = sliderValue()
        let base: Double = 0.075
        let value = base + (1.0 - base) * s
        return value * opacity
    }

    private var textColor: Color {
        if isDeletionActive {
            return Theme.dangerColor
        }
        if isPreview {
            return isUndersized ? Theme.dangerColor : colorStore.accentColor
        }
        return colorStore.accentColor
    }

    // Live resize snapping helper
    private func applyLiveResizeSnapping(newStart: inout CGPoint, newEnd: inout CGPoint) {
        guard let monitor = monitor else { return }
        let proposed = TileUtils.calculateTileRect(start: newStart, end: newEnd)
        let original = rect // current stored rect before applying
        let commandActive = NSEvent.modifierFlags.contains(.command)
        commandTracker.setPressed(commandActive)
        let shouldSnap = !commandActive
        var snapped = proposed

        // Decide which edges user is manipulating by comparing to original
        let resizingLeft = abs(proposed.minX - original.minX) > 0.1
        let resizingRight = abs(proposed.maxX - original.maxX) > 0.1
        let resizingTop = abs(proposed.minY - original.minY) > 0.1
        let resizingBottom = abs(proposed.maxY - original.maxY) > 0.1

        let monitorWidth = max(0, CGFloat(monitor.totalWidth))
        let monitorHeight = max(0, CGFloat(monitor.totalHeight) - menuBarHeight)

        if shouldSnap {
            let otherRects = allTiles.filter { $0.id != tileId }.map { TileUtils.viewRect(for: $0, monitor: monitor, menuBarHeight: menuBarHeight) }

            // Collect candidate edges
            let hTargets = ([CGFloat(0), monitorWidth] + otherRects.flatMap { [$0.minX, $0.maxX] }).sorted()
            let vTargets = ([CGFloat(0), monitorHeight] + otherRects.flatMap { [$0.minY, $0.maxY] }).sorted()

            func nearest(to value: CGFloat, in targets: [CGFloat]) -> CGFloat? {
                guard let n = targets.min(by: { abs($0 - value) < abs($1 - value) }), abs(n - value) <= TileUtils.snapThresholdValue else { return nil }
                return n
            }

            if resizingLeft, let snap = nearest(to: proposed.minX, in: hTargets) {
                let delta = snap - proposed.minX
                snapped.origin.x += delta
                snapped.size.width -= delta
            }
            if resizingRight, let snap = nearest(to: proposed.maxX, in: hTargets) {
                snapped.size.width += (snap - proposed.maxX)
            }
            if resizingTop, let snap = nearest(to: proposed.minY, in: vTargets) {
                let delta = snap - proposed.minY
                snapped.origin.y += delta
                snapped.size.height -= delta
            }
            if resizingBottom, let snap = nearest(to: proposed.maxY, in: vTargets) {
                snapped.size.height += (snap - proposed.maxY)
            }

            var guides: [SnapGuide] = []
            let accent = colorStore.accentColor
            let epsilon: CGFloat = 0.5
            if resizingLeft && abs(snapped.minX - proposed.minX) > epsilon { guides.append(SnapGuide(position: snapped.minX, isVertical: true, color: accent)) }
            if resizingRight && abs(snapped.maxX - proposed.maxX) > epsilon { guides.append(SnapGuide(position: snapped.maxX, isVertical: true, color: accent)) }
            if resizingTop && abs(snapped.minY - proposed.minY) > epsilon { guides.append(SnapGuide(position: snapped.minY, isVertical: false, color: accent)) }
            if resizingBottom && abs(snapped.maxY - proposed.maxY) > epsilon { guides.append(SnapGuide(position: snapped.maxY, isVertical: false, color: accent)) }
            activeGuidelines = guides
        } else {
            activeGuidelines.removeAll()
        }

        // Enforce minimum size regardless of snapping state
    if snapped.width < 150 { snapped.size.width = max(150, proposed.width) }
    if snapped.height < 150 { snapped.size.height = max(150, proposed.height) }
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

        // Update start/end points from snapped (or unsnapped) rect
        newStart = CGPoint(x: snapped.minX, y: snapped.minY)
        newEnd = CGPoint(x: snapped.maxX, y: snapped.maxY)
    }
}

// MARK: - Snap Guideline Support
private struct SnapGuide: Identifiable {
    let _id = UUID()
    let position: CGFloat
    let isVertical: Bool
    let color: Color
    var id: UUID { _id }
}

private extension TilePreviewView {
    func updateGuidelines(snapped: CGRect, original: CGRect, otherRects: [CGRect], monitor: Monitor) {
        guard !isCommandKeyPressed else {
            activeGuidelines.removeAll()
            return
        }
        // Build guidelines only for edges that actually snapped (difference beyond epsilon)
        var newGuides: [SnapGuide] = []
        let accent = colorStore.accentColor
        let epsilon: CGFloat = 0.5
        if abs(snapped.minX - original.minX) > epsilon { newGuides.append(SnapGuide(position: snapped.minX, isVertical: true, color: accent)) }
        if abs(snapped.maxX - original.maxX) > epsilon { newGuides.append(SnapGuide(position: snapped.maxX, isVertical: true, color: accent)) }
        if abs(snapped.minY - original.minY) > epsilon { newGuides.append(SnapGuide(position: snapped.minY, isVertical: false, color: accent)) }
        if abs(snapped.maxY - original.maxY) > epsilon { newGuides.append(SnapGuide(position: snapped.maxY, isVertical: false, color: accent)) }
        activeGuidelines = newGuides
    }
}
