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
