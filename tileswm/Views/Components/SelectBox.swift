import SwiftUI

struct SelectBoxStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    private var hoverBackgroundColor: Color {
        colorScheme == .dark ?
            Color(red: 162/255, green: 162/255, blue: 165/255).opacity(0.7) :
            Color(white: 1.0)
    }

    private var buttonBackgroundColor: Color {
        colorScheme == .dark ?
            Color(red: 70/255, green: 70/255, blue: 70/255) :  // #464646
            Color(red: 232/255, green: 232/255, blue: 232/255) // #E8E8E8
    }

    private var borderColor: Color {
        colorScheme == .dark ?
            Color.black.opacity(0.6) :
            Color.gray.opacity(0.3)
    }

    func body(content: Content) -> some View {
        content
            .pickerStyle(.menu)
            .menuStyle(
                BorderlessButtonMenuStyle(
                    backgroundColor: buttonBackgroundColor,
                    borderColor: borderColor,
                    borderWidth: 0.5
                )
            )
            .foregroundColor(.primary)
            .buttonStyle(.borderless)
            .padding(.vertical, 4)
            .padding(.leading, 6)
            .padding(.trailing, -2)
            .background(isHovered ? hoverBackgroundColor : Color.clear)
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isHovered ? borderColor : Color.clear, lineWidth: 0.5)
            )
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

// Add a custom BorderlessButtonMenuStyle
struct BorderlessButtonMenuStyle: MenuStyle {
    let backgroundColor: Color
    let borderColor: Color
    let borderWidth: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        Menu(configuration)
            .background(backgroundColor)
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(borderColor, lineWidth: borderWidth)
            )
    }
}

struct selectBox<T: Identifiable & CustomStringConvertible & Hashable>: View {
    let title: String
    let items: [T]
    let selectedItem: T
    let onSelect: (T) -> Void

    var body: some View {
        Picker(title, selection: Binding(
            get: { selectedItem },
            set: { onSelect($0) }
        )) {
            ForEach(items) { item in
                // Force primary text color so global accent/tint changes do not recolor menu labels
                Text(item.description)
                    .foregroundStyle(.primary)
                    .tag(item)
            }
        }
        .labelsHidden()
        .modifier(SelectBoxStyle())
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
