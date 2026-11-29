// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

struct ResizeHandle: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var colorStore = ColorStore.shared
    let color: Color
    let corner: Corner
    let onResize: ((CGPoint) -> Void)?
    let onStart: (() -> Void)?
    let onEnd: (() -> Void)?
    @State private var isResizing: Bool = false

    enum Corner {
        case topLeft, topRight, bottomLeft, bottomRight

        var rotation: Double {
            switch self {
                case .topLeft: return -45
                case .topRight: return 45
                case .bottomLeft: return 225
                case .bottomRight: return 135
            }
        }
    }

    private var cursor: NSCursor {
        let symbolName = corner.isLeftDiagonal ?
            "arrow.up.left.and.arrow.down.right" :
            "arrow.up.right.and.arrow.down.left"

        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)  // Reduced size and weight
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)!
        let configuredImage = image.withSymbolConfiguration(config)!

        if colorScheme == .dark {
            configuredImage.isTemplate = true
            configuredImage.lockFocus()
            NSColor.white.set()
            NSRect(origin: .zero, size: configuredImage.size).fill(using: .sourceAtop)
            configuredImage.unlockFocus()
        }
        return NSCursor(image: configuredImage, hotSpot: NSPoint(x: configuredImage.size.width/2, y: configuredImage.size.height/2))
    }

    var body: some View {
        ZStack {
            // Invisible larger hit target
            Rectangle()
                .fill(Color.clear)
                .frame(width: 34, height: 34) // Larger forgiving target
                .contentShape(Rectangle())
            Image(systemName: "chevron.up")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(color.opacity(isResizing ? 1.0 : 0.9))
                .rotationEffect(.degrees(corner.rotation))
                .padding(4)
                .frame(width: 16, height: 16)
                .background(
                    Circle()
            .fill(colorStore.accentColor.opacity(0.15))
                        .scaleEffect(isResizing ? 1.1 : 0.9)
                        .opacity(0.7)
                        .blur(radius: 0.5)
                        .animation(.easeInOut(duration: 0.15), value: isResizing)
                )
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { value in
                    if !isResizing {
                        isResizing = true
                        cursor.set()
                        onStart?()
                    }
                    onResize?(value.location)
                }
                .onEnded { _ in
                    if isResizing { onEnd?() }
                    isResizing = false
                    NSCursor.arrow.set()
                }
        )
        .onHover { isHovered in
            if isHovered && !isResizing {
                cursor.set()
            } else if !isResizing {
                NSCursor.arrow.set()
            }
        }
        .onDisappear {
            if !isResizing {
                NSCursor.arrow.set()
            }
        }
    }
}

extension ResizeHandle.Corner {
    var isLeftDiagonal: Bool {
        switch self {
        case .topLeft, .bottomRight: return true
        case .topRight, .bottomLeft: return false
        }
    }
}

// MARK: - Edge Resize Handle (Top, Right, Bottom, Left)
struct EdgeResizeHandle: View {
    enum Edge {
        case top, right, bottom, left

        var cursor: NSCursor {
            switch self {
            case .top, .bottom:
                return NSCursor.resizeUpDown
            case .left, .right:
                return NSCursor.resizeLeftRight
            }
        }

        // Preferred size for the handle visual; horizontal edges are wider than tall, vertical vice-versa
        var size: CGSize {
            switch self {
            case .top, .bottom:
                return CGSize(width: 24, height: 6)
            case .left, .right:
                return CGSize(width: 6, height: 24)
            }
        }
    }

    let color: Color
    let edge: Edge
    let length: CGFloat
    let thickness: CGFloat
    let onResize: ((CGPoint) -> Void)?
    let onStart: (() -> Void)?
    let onEnd: (() -> Void)?
    @State private var isResizing: Bool = false
    @ObservedObject private var colorStore = ColorStore.shared

    var body: some View {
        let visualThickness: CGFloat = thickness
    let hitThickness: CGFloat = 18 // Larger hit area for easier edge grabs

        let visualSize: CGSize = {
            switch edge {
            case .top, .bottom:
                return CGSize(width: max(0, length), height: visualThickness)
            case .left, .right:
                return CGSize(width: visualThickness, height: max(0, length))
            }
        }()

        // Preserve 20px corner space by not extending hit box along axis beyond provided length.
        // We only increase thickness perpendicular to the edge for forgiveness.
        let hitSize: CGSize = {
            switch edge {
            case .top, .bottom:
                return CGSize(width: max(0, length), height: hitThickness)
            case .left, .right:
                return CGSize(width: hitThickness, height: max(0, length))
            }
        }()

        return ZStack {
            // Invisible larger hit area
            Rectangle()
                .fill(Color.clear)
                .frame(width: hitSize.width, height: hitSize.height)
                .contentShape(Rectangle())

            // Visual slim bar
            RoundedRectangle(cornerRadius: 0)
                .fill(color.opacity(isResizing ? 0.9 : 0.6))
                .frame(width: visualSize.width, height: visualSize.height)
                .overlay(
                    RoundedRectangle(cornerRadius: 0)
                        .stroke(colorStore.accentColor.opacity(isResizing ? 0.9 : 0.3), lineWidth: 1)
                )
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { value in
                    if !isResizing {
                        isResizing = true
                        edge.cursor.set()
                        onStart?()
                    }
                    onResize?(value.location)
                }
                .onEnded { _ in
                    if isResizing { onEnd?() }
                    isResizing = false
                    NSCursor.arrow.set()
                }
        )
        .onHover { isHovered in
            if isHovered && !isResizing {
                edge.cursor.set()
            } else if !isResizing {
                NSCursor.arrow.set()
            }
        }
        .onDisappear {
            if !isResizing {
                NSCursor.arrow.set()
            }
        }
    }
}
