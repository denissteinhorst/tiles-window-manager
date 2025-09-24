import SwiftUI
import AppKit

struct ResizeHandle: View {
    @Environment(\.colorScheme) private var colorScheme
    let color: Color
    let corner: Corner
    let onResize: ((CGPoint) -> Void)?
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
        Image(systemName: "chevron.up")
            .font(.system(size: 12, weight: .semibold))  // Reduced size and weight
            .foregroundColor(color)
            .rotationEffect(.degrees(corner.rotation))
            .padding(4)
            .frame(width: 16, height: 16)  // Reduced frame size
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        if !isResizing {
                            isResizing = true
                            cursor.set()
                        }
                        onResize?(value.location)
                    }
                    .onEnded { _ in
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
    @State private var isResizing: Bool = false

    var body: some View {
        // A subtle, stroke-aligned handle for edges
        let cornerRadius: CGFloat = 0
        let size: CGSize = {
            switch edge {
            case .top, .bottom:
                return CGSize(width: max(0, length), height: thickness)
            case .left, .right:
                return CGSize(width: thickness, height: max(0, length))
            }
        }()

        return RoundedRectangle(cornerRadius: cornerRadius)
            .fill(color)
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        if !isResizing {
                            isResizing = true
                            edge.cursor.set()
                        }
                        onResize?(value.location)
                    }
                    .onEnded { _ in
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
