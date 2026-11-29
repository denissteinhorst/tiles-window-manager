// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

import Combine
/// A compact, non-interactive miniature preview of a profile's tile layout.
/// Shows all monitors (laid out using their frameX ordering) and their tiles scaled
/// into a small fixed preview rectangle. Intended for use in list rows.
struct MiniProfileTilesView: View {
    // We only keep an ID; we always resolve the freshest profile from the store so updates propagate.
    let profileId: UUID
    // Whether this preview should be highlighted (colored) when the app is active.
    // Non-highlighted previews render using the inactive-window style regardless of app focus.
    let highlight: Bool
    @ObservedObject private var store = ProfileStore.shared

    @State private var isAppActive: Bool = NSApplication.shared.isActive
    // Visual model
    private struct MonitorVisual: Identifiable {
        let id = UUID()
        let monitorIndex: Int
        let frame: CGRect   // monitor frame normalized (origin relative to first monitor X)
        let tiles: [CGRect] // tiles in monitor-local coordinates
    }

    private var profile: Profile? { store.profiles.first(where: { $0.id == profileId }) }

    private var visuals: [MonitorVisual] {
        guard let profile = profile, !profile.monitors.isEmpty else { return [] }
        // Normalize to the minimum X/Y (global-like space in points)
        let minX = profile.monitors.map { $0.frameX }.min() ?? 0
        let minY = profile.monitors.map { $0.frameY }.min() ?? 0

        // Build raw frames (bottom-left origin)
        let rawFrames: [(idx: Int, frame: CGRect, tiles: [CGRect])] = profile.monitors
            .enumerated()
            .map { (idx, monitor) in
                let frame = CGRect(
                    x: monitor.frameX - minX,
                    y: monitor.frameY - minY,
                    width: monitor.totalWidth,
                    height: monitor.totalHeight
                )
                let tiles = monitor.tiles.map { tile in
                    CGRect(x: tile.startX,
                           y: tile.startY,
                           width: max(1, tile.endX - tile.startX),
                           height: max(1, tile.endY - tile.startY))
                }
                return (idx, frame, tiles)
            }

        // Flip Y into UI space (top-left origin) by using the overall maxY as baseline
        let maxY = rawFrames.map { $0.frame.maxY }.max() ?? 0
        return rawFrames.map { entry in
            let flippedY = maxY - entry.frame.maxY
            let uiFrame = CGRect(x: entry.frame.minX, y: flippedY, width: entry.frame.width, height: entry.frame.height)
            return MonitorVisual(monitorIndex: entry.idx, frame: uiFrame, tiles: entry.tiles)
        }
    }

    private var bounding: CGRect {
        guard !visuals.isEmpty else { return .zero }
        let maxX = visuals.map { $0.frame.maxX }.max() ?? 1
        let maxY = visuals.map { $0.frame.maxY }.max() ?? 1
        return CGRect(x: 0, y: 0, width: maxX, height: maxY)
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let bw = max(1, bounding.width)
            let bh = max(1, bounding.height)
            let scale = min(size.width / bw, size.height / bh)
            let monitorGap: CGFloat = 4 * scale // gap inside preview between monitors visually
            // Center content vertically & horizontally inside available geometry
            let contentWidth = bw * scale
            let contentHeight = bh * scale
            let horizontalOffset = max(0, (size.width - contentWidth) / 2)
            let verticalOffset = max(0, (size.height - contentHeight) / 2)

            ZStack {
                if visuals.isEmpty || visuals.allSatisfy({ $0.tiles.isEmpty }) {
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.secondary.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4,3]))
                        .overlay(
                            Text(LocalizationService.shared.string("profiles.no_tiles"))
                                .font(.system(size: 8, weight: .regular, design: .monospaced))
                                .foregroundColor(.secondary.opacity(0.6))
                        )
                } else {
                    ForEach(visuals) { mv in
                        // Monitor rect (centered using offsets)
                        let monitorRect = CGRect(x: mv.frame.minX * scale + horizontalOffset,
                                                 y: mv.frame.minY * scale + verticalOffset,
                                                 width: mv.frame.width * scale,
                                                 height: mv.frame.height * scale)

                        // Monitor background & border (no index badge anymore)
                        let insetRect = monitorRect.insetBy(dx: monitorGap/4, dy: monitorGap/4)
                        Path { $0.addRect(insetRect) }
                            .fill(Color.secondary.opacity(0.08))
                        Path { $0.addRect(insetRect) }
                            .stroke(Color.secondary.opacity(0.45), lineWidth: 1)

                        // Tiles (no numbering)
                        ForEach(Array(mv.tiles.enumerated()), id: \.offset) { _, tile in
                            let tileRect = CGRect(
                                x: tile.minX * scale + insetRect.minX,
                                y: tile.minY * scale + insetRect.minY,
                                width: max(1, tile.width * scale - monitorGap/4),
                                height: max(1, tile.height * scale - monitorGap/4)
                            )
                            // Fill + semi-transparent stroke (50% opacity)
                            // Only color when this preview is highlighted AND the app is active.
                            let useAccent = highlight && isAppActive
                            Path { $0.addRect(tileRect) }
                                .fill(useAccent ? ColorStore.shared.accentColor.opacity(0.18) : Color.secondary.opacity(0.12))
                            Path { $0.addRect(tileRect) }
                                .stroke(useAccent ? ColorStore.shared.accentColor.opacity(0.5) : Color.secondary.opacity(0.35), lineWidth: 0.8)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LocalizationService.shared.string("profiles.tile_layout_preview")))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isAppActive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            isAppActive = false
        }
    }
}
