import SwiftUI

/// View modifier that provides instant tooltip display on hover
struct InstantTooltipModifier: ViewModifier {
    let text: String
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                isHovered = hovering
            }
            .overlay(alignment: .top) {
                if isHovered {
                    Text(text)
                        .font(.system(size: 11))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color(nsColor: .controlBackgroundColor))
                                .shadow(color: .black.opacity(0.25), radius: 4, x: 0, y: 2)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color(nsColor: .separatorColor), lineWidth: 0.5)
                        )
                        .offset(y: -30)
                        .fixedSize()
                        .transition(.opacity.animation(.easeInOut(duration: 0.1)))
                        .zIndex(1000)
                }
            }
    }
}

extension View {
    /// Displays an instant tooltip on hover
    /// - Parameter text: The tooltip text to display
    func instantTooltip(_ text: String) -> some View {
        self.modifier(InstantTooltipModifier(text: text))
    }
}
