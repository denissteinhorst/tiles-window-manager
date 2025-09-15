import SwiftUI

struct DebugViewGlobalsObserver: View {
    @StateObject private var globalStore = GlobalStore.shared
    @Binding var cursorPosition: CursorPosition

    private var globalProperties: [(String, String)] {
        let global = globalStore.global
        let props = NSMutableArray()

        // Add cursor position
        props.add(("Cursor Position", cursorPosition.description))

        // Cache the mirror reflection
        let mirror = Mirror(reflecting: global)
        mirror.children.forEach { child in
            if let label = child.label {
                let formattedLabel = formatPropertyLabel(label)
                let value = formatPropertyValue(child.value)
                props.add((formattedLabel, value))
            }
        }

        return (props as! [(String, String)]).sorted(by: { $0.0 < $1.0 })
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
            ForEach(globalProperties, id: \.0) { property in
                DebugGridCell(title: property.0, value: property.1)
                    .id(property.0)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)

    }

    private func formatPropertyLabel(_ label: String) -> String {
        var result = ""
        for char in label {
            if char.isUppercase && !result.isEmpty {
                result.append(" ")
            }
            if result.isEmpty {
                result.append(char.uppercased())
            } else {
                result.append(char)
            }
        }
        return result
    }

    private func formatPropertyValue(_ value: Any) -> String {
        switch value {
        case let optionalString as Optional<String>:
            return optionalString ?? "none"
        case is Bool:
            return String(describing: value)
        case let displayable as CustomStringConvertible:
            return displayable.description
        default:
            return String(describing: value)
        }
    }
}
