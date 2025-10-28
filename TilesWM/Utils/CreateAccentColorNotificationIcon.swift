import AppKit
import CoreGraphics

/// Generates a small colored square icon for notifications indicating the active accent color.
/// The square is designed to align visually with the notification text baseline.
func createAccentColorNotificationIcon(color: NSColor, size: CGFloat = 64) -> NSImage? {
    // Create a square canvas with the specified size
    let canvasSize = NSSize(width: size, height: size)
    let image = NSImage(size: canvasSize)

    image.lockFocus()
    defer { image.unlockFocus() }

    // Clear background
    NSColor.clear.setFill()
    NSBezierPath(rect: NSRect(origin: .zero, size: canvasSize)).fill()

    // Calculate the square dimensions
    // We want a smaller square that will align with text when macOS positions it
    // The notification system typically adds padding and scales images
    let squareSize: CGFloat = size * 0.75
    let offset = (size - squareSize) / 2
    let squareRect = NSRect(x: offset, y: offset, width: squareSize, height: squareSize)

    // Draw the colored square with rounded corners for a polished look
    let cornerRadius: CGFloat = squareSize * 0.15
    let path = NSBezierPath(roundedRect: squareRect, xRadius: cornerRadius, yRadius: cornerRadius)

    // Fill with the accent color
    color.setFill()
    path.fill()

    // Optional: Add a subtle border for better definition
    let borderColor = NSColor.black.withAlphaComponent(0.15)
    borderColor.setStroke()
    path.lineWidth = 1.0
    path.stroke()

    return image
}

/// Saves an NSImage to a temporary file location suitable for UNNotificationAttachment.
/// Returns the file URL if successful, nil otherwise.
func saveImageToTempFile(_ image: NSImage, identifier: String) -> URL? {
    guard let tiffData = image.tiffRepresentation,
          let bitmapImage = NSBitmapImageRep(data: tiffData),
          let pngData = bitmapImage.representation(using: .png, properties: [:]) else {
        return nil
    }

    let tempDir = FileManager.default.temporaryDirectory
    let fileName = "accent-color-\(identifier).png"
    let fileURL = tempDir.appendingPathComponent(fileName)

    do {
        try pngData.write(to: fileURL, options: .atomic)
        return fileURL
    } catch {
        return nil
    }
}
