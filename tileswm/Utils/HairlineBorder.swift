import SwiftUI

struct HairlineBorder: ViewModifier {
    let color: Color

    func body(content: Content) -> some View {
        content.overlay(
            RoundedRectangle(cornerRadius: 8)
                .inset(by: 0.5)
                .strokeBorder(color, lineWidth: 0.5 / NSScreen.main!.backingScaleFactor)
        )
    }
}

extension View {
    func hairlineBorder(color: Color = .gray.opacity(0.6)) -> some View {
        modifier(HairlineBorder(color: color))
    }
}
