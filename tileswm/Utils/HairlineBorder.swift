import SwiftUI

struct HairlineBorder: ViewModifier {
    let color: Color
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        // Match BackupView styling: simple 1pt stroke around a rounded rectangle.
        content.background(
            RoundedRectangle(cornerRadius: cornerRadius)
                .stroke(color, lineWidth: 1)
        )
    }
}

extension View {
    func hairlineBorder(color: Color = .gray.opacity(0.3), cornerRadius: CGFloat = 8) -> some View {
        modifier(HairlineBorder(color: color, cornerRadius: cornerRadius))
    }
}
