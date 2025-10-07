import SwiftUI
import AppKit

struct ProfileEditorView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var profileController: ProfileListViewController
    @ObservedObject private var windowController: ProfileEditorViewController

    // Add this property to control view mode
    private let isOverlayMode: Bool
    // Bind this editor instance to a specific monitor when present
    private let targetMonitor: Monitor?

    @State private var isEditingName = false
    @State private var dragStart: CGPoint?
    @State private var currentDragPosition: CGPoint?
    @State private var isMouseInView = true
    @State private var highlightedTileId: UUID?
    @State private var highlightTimer: Timer?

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
                    // Determine overlay opacity from profile (default 0.25)
                    let currentOverlayOpacity: Double = {
                        if isOverlayMode, let profile = windowController.updatedProfile {
                            return min(max(profile.overlayOpacity, 0.0), 1.0)
                        }
                        return isOverlayMode ? 0.25 : 0.75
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

                    // Profile name VStack
                    VStack(spacing: 20) {
                        if let profile = windowController.updatedProfile {
                            profileNameView(profile: profile)
                                .opacity(isOverlayMode ? 0.5 : 1.0)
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
                    .help("🟢Close Settings")
                    .contentShape(Rectangle())
            }
            Spacer()
        }
        .allowsHitTesting(true)
        .zIndex(1000) // Increase z-index even more
    }

    @ViewBuilder
    private func profileNameView(profile: Profile) -> some View {
        Group {
            if isEditingName {
                TextField("Profile Name", text: Binding(
                    get: { profile.name },
                    set: { windowController.validateAndUpdateProfileName($0, for: profile) }
                ))
                .font(.system(size: 40, weight: .bold))
                .multilineTextAlignment(.center)
                .textFieldStyle(PlainTextFieldStyle())
                .foregroundColor(Color.primary.opacity(0.5))
                .onSubmit {
                    isEditingName = false
                    windowController.updateProfileAndSave()
                }
                .onChange(of: isEditingName) { oldValue, newValue in
                    if !newValue {
                        windowController.updateProfileAndSave()
                    }
                }
            } else {
                Text(profile.name)
                    .font(.system(size: 40, weight: .bold))
                    .foregroundColor(Color.primary.opacity(0.5))
                    .onTapGesture {
                        isEditingName = true
                    }
            }
        }
    }
}
