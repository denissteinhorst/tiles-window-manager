import SwiftUI

struct MenuRowStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let isHovered: Bool

    func body(content: Content) -> some View {
        content
            .frame(height: Theme.Sizes.rowHeight)
            .padding(.vertical, Theme.Padding.vertical)
            .padding(.horizontal, Theme.Padding.horizontal)
            .background(isHovered ? RoundedRectangle(cornerRadius: Theme.Sizes.cornerRadius).fill(Color.accentColor) : nil)
            .foregroundColor(isHovered ? .white : Theme.textColor(for: colorScheme))
    }
}

extension View {
    func menuRowStyle(isHovered: Bool = false) -> some View {
        modifier(MenuRowStyle(isHovered: isHovered))
    }
}
