// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

struct ProfileEditorView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var profileController: ProfileListViewController
    @ObservedObject private var windowController: ProfileEditorViewController
    @ObservedObject private var globalStore = GlobalStore.shared
    @ObservedObject private var colorStore = ColorStore.shared

    // Add this property to control view mode
    private let isOverlayMode: Bool
    // Bind this editor instance to a specific monitor when present
    private let targetMonitor: Monitor?

    // Name is display-only in the editor; editing is disabled
    @State private var dragStart: CGPoint?
    @State private var currentDragPosition: CGPoint?
    @State private var isMouseInView = true
    @State private var highlightedTileId: UUID?
    @State private var highlightTimer: Timer?

    // Onboarding text glow animation states
    @State private var showFirstMessage = false
    @State private var showSecondMessage = false
    @State private var firstMessageGlow = false
    @State private var secondMessageGlow = false

    private func updateHighlightedTile() {
        guard let profile = windowController.updatedProfile,
              let monitor = targetMonitor ?? getCurrentMonitor(),
              let monitorTiles = profile.monitors.first(where: { $0.device == monitor.device })?.tiles else {
            highlightedTileId = nil
            return
        }
        // If a tile operation is active, keep the locked highlight
        if ProfileEditorViewController.isPerformingTileOperation,
           let locked = ProfileEditorViewController.lockedHighlightTileId {
            if highlightedTileId != locked {
                highlightedTileId = locked
            }
            return
        }
        // Convert global cursor position to monitor-local when possible
        let globalCursor = EventTapManager.shared.getCurrentCursorPosition().cgPoint
        let cursor: CGPoint = {
            if let m = targetMonitor ?? getCurrentMonitor(),
               let displayID = MonitorManager.shared.displayID(forName: m.device),
               let runtime = MonitorManager.shared.monitor(withID: displayID) {
                return runtime.globalToLocal(globalCursor)
            }
            // Fallback: assume cursor is already in local space
            return globalCursor
        }()
        let matchedTile = TileUtils.findMatchingTile(
            cursorPosition: cursor,
            tiles: monitorTiles,
            previousHighlightedId: highlightedTileId,
            hysteresis: 8,
            softEdge: 6 // a few extra pixels forgiveness for resize targeting
        )
        highlightedTileId = matchedTile?.id
    }

    init(profileController: ProfileListViewController,
         windowController: ProfileEditorViewController,
         isOverlayMode: Bool = false,
         targetMonitor: Monitor? = nil) {  // Add default parameter
        self.profileController = profileController
        self.windowController = windowController
        self.isOverlayMode = isOverlayMode
        self.targetMonitor = targetMonitor
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Background and other elements (move them to the back)
                ZStack {
                    // Determine overlay opacity from profile
                    // EditorViewBrightness (profile.overlayOpacity) with multiplier x2 in editor,
                    // and raw value in overlay mode. Values are clamped to 0...1.
                    let currentOverlayOpacity: Double = {
                        guard let profile = windowController.updatedProfile else {
                            return isOverlayMode ? 0.25 : 0.75
                        }
                        let base = profile.overlayOpacity
                        if isOverlayMode {
                            return min(max(base, 0.0), 1.0)
                        } else {
                            return min(max(base * 2.75, 0.0), 1.0)
                        }
                    }()
                    Color(NSColor.windowBackgroundColor)
                        .opacity(currentOverlayOpacity)
                        .ignoresSafeArea()

                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    if dragStart == nil {
                                        // Constrain the start point in monitor-local space
                                        if let monitor = targetMonitor ?? getCurrentMonitor() {
                                            let constrainedX = max(0, min(value.startLocation.x, CGFloat(monitor.totalWidth)))
                                            let constrainedY = max(0, min(value.startLocation.y, CGFloat(monitor.totalHeight)))
                                            dragStart = CGPoint(x: constrainedX, y: constrainedY)
                                        } else {
                                            dragStart = value.startLocation
                                        }
                                    }

                                    // Constrain the current point
                                    if let monitor = targetMonitor ?? getCurrentMonitor() {
                                        let constrainedX = max(0, min(value.location.x, CGFloat(monitor.totalWidth)))
                                        let constrainedY = max(0, min(value.location.y, CGFloat(monitor.totalHeight)))
                                        currentDragPosition = CGPoint(x: constrainedX, y: constrainedY)
                                    }
                                }
                                .onEnded { _ in
                                    let monitor = targetMonitor ?? getCurrentMonitor()
                                    windowController.createTileFromDrag(start: dragStart, end: currentDragPosition, currentMonitor: monitor)
                                    dragStart = nil
                                    currentDragPosition = nil
                                }
                        )
                        .onHover { isHovering in
                            isMouseInView = isHovering
                        }

                    if let start = dragStart, let current = currentDragPosition {
                        let rect = TileUtils.calculateTileRect(start: start, end: current)
                        let isUndersized = !TileUtils.validateTileSize(width: rect.width, height: rect.height)

                        TilePreviewView(
                            startPoint: start,
                            currentPoint: current,
                            isUndersized: isUndersized
                        )
                    }

                    if let profile = windowController.updatedProfile {
                        TileUtils.renderTilesForProfile(
                            profile,
                            currentMonitor: targetMonitor ?? getCurrentMonitor(),
                            windowController: windowController,
                            highlightedTileId: highlightedTileId
                        )
                    }

                    // Profile name or onboarding hint
                    VStack(spacing: 20) {
                        if let profile = windowController.updatedProfile {
                            // Onboarding text appears only for the first profile when onboarding isn't suppressed and editor is not overlay.
                            let isFirstProfile = profileController.profiles.count == 1 && profileController.profiles.first?.id == profile.id
                            let tileCount = profile.monitors.reduce(0) { $0 + $1.tiles.count }
                            let onboardingEnabled = (!isOverlayMode && !globalStore.suppressOnboarding && isFirstProfile)

                            let displayText: String = {
                                guard onboardingEnabled else { return profile.name }
                                if tileCount == 0 {
                                    return LocalizationService.shared.string("profile_editor.first_tile_hint")
                                } else {
                                    // Persist while the window is open as long as there is at least one tile.
                                    return LocalizationService.shared.string("profile_editor.adjust_hint")
                                }
                            }()

                            let isFirstMessage = onboardingEnabled && tileCount == 0
                            let isSecondMessage = onboardingEnabled && tileCount > 0

                            Text(displayText)
                                .font(.system(size: 40, weight: .bold))
                                .foregroundColor(
                                    (isFirstMessage && firstMessageGlow) || (isSecondMessage && secondMessageGlow)
                                        ? colorStore.accentColor
                                        : Color.primary.opacity(0.5)
                                )
                                .opacity(isOverlayMode ? 0.5 : 1.0)
                                .allowsHitTesting(false) // prevent interactions
                                .onAppear {
                                    // Trigger first message glow on appear if it's showing
                                    if isFirstMessage && !showFirstMessage {
                                        showFirstMessage = true
                                        // Add a small delay before glowing
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                            withAnimation(.easeInOut(duration: 0.6)) {
                                                firstMessageGlow = true
                                            }
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                                withAnimation(.easeInOut(duration: 0.6)) {
                                                    firstMessageGlow = false
                                                }
                                            }
                                        }
                                    }
                                }
                                .onChange(of: isFirstMessage) { _, newValue in
                                    if newValue && !showFirstMessage {
                                        showFirstMessage = true
                                        // Trigger glow animation
                                        withAnimation(.easeInOut(duration: 0.6)) {
                                            firstMessageGlow = true
                                        }
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                            withAnimation(.easeInOut(duration: 0.6)) {
                                                firstMessageGlow = false
                                            }
                                        }
                                    }
                                }
                                .onChange(of: isSecondMessage) { _, newValue in
                                    if newValue && !showSecondMessage {
                                        showSecondMessage = true
                                        // Trigger glow animation
                                        withAnimation(.easeInOut(duration: 0.6)) {
                                            secondMessageGlow = true
                                        }
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                            withAnimation(.easeInOut(duration: 0.6)) {
                                                secondMessageGlow = false
                                            }
                                        }
                                    }
                                }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .position(
                        x: geometry.size.width / 2,
                        y: geometry.size.height / 2
                    )
                }

                // Close button on top
                if !isOverlayMode {
                    closeButton
                        .zIndex(999) // Ensure it's always on top
                }
            }
        }
        .transaction { tx in
            if globalStore.animationsDisabled {
                tx.disablesAnimations = true
            }
        }
        .onAppear {
            // Ensure we have the latest profile data when view appears
            if let currentProfile = windowController.updatedProfile,
               let latestProfile = profileController.profiles.first(where: { $0.id == currentProfile.id }) {
                windowController.updateProfile(latestProfile)
            }
            // Prime and start polling highlight
            updateHighlightedTile()
            highlightTimer?.invalidate()
            highlightTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
                updateHighlightedTile()
            }
            RunLoop.main.add(highlightTimer!, forMode: .common)
        }
        .onDisappear {
            highlightTimer?.invalidate()
            highlightTimer = nil
        }
        .onChange(of: windowController.shouldDismiss) { oldValue, newValue in
            if newValue {
                if let window = NSApplication.shared.windows.first(where: { $0.contentView?.subviews.contains(where: { $0 is NSHostingView<ProfileEditorView> }) ?? false }) {
                    window.close()
                }
                windowController.shouldDismiss = false  // Reset the flag
            }
        }
    }

    @ViewBuilder
    private var closeButton: some View {
        VStack {
            HStack {
                Spacer()
                Image(systemName: "xmark")
                    .font(.system(size: 30))
                    .padding(.top, 16)
                    .padding(.trailing, 16)
                    .onHoverShowPointer()
                    .onTapGesture {
                        DispatchQueue.main.async {
                            windowController.closeWindow()
                            // Direct window close as fallback
                            if let window = NSApplication.shared.windows.first(where: { $0.contentView?.subviews.contains(where: { $0 is NSHostingView<ProfileEditorView> }) ?? false }) {
                                window.orderOut(nil)
                                window.close()
                            }
                        }
                    }
                    .help(LocalizationService.shared.string("profile_editor.close"))
                    .contentShape(Rectangle())
            }
            Spacer()
        }
        .allowsHitTesting(true)
        .zIndex(1000) // Increase z-index even more
    }

    // Removed editable name view; name is display-only in the editor
}
