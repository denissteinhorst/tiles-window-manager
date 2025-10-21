import SwiftUI

private enum InstantTooltipConstants {
    static let coordinateSpaceName = "InstantTooltipSpace"
    static let horizontalPadding: CGFloat = 8
    static let verticalSpacing: CGFloat = 8
    static let minimumTopInset: CGFloat = 6
    static let animation = Animation.easeInOut(duration: 0.1)
}

private struct InstantTooltipData: Identifiable {
    let id: UUID
    let text: String
    let anchor: Anchor<CGRect>
}

private struct InstantTooltipPreferenceKey: PreferenceKey {
    static var defaultValue: [InstantTooltipData] = []

    static func reduce(value: inout [InstantTooltipData], nextValue: () -> [InstantTooltipData]) {
        value.append(contentsOf: nextValue())
    }
}

private struct InstantTooltipHostKey: EnvironmentKey {
    static let defaultValue = false
}

private extension EnvironmentValues {
    var instantTooltipHostEnabled: Bool {
        get { self[InstantTooltipHostKey.self] }
        set { self[InstantTooltipHostKey.self] = newValue }
    }
}

private struct InstantTooltipBubble: View {
    let text: String

    var body: some View {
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
            .fixedSize()
            .allowsHitTesting(false)
    }
}

private struct InstantTooltipAnchorWriter: View {
    let id: UUID
    let text: String
    let isActive: Bool

    var body: some View {
        Color.clear
            .anchorPreference(key: InstantTooltipPreferenceKey.self, value: .bounds) { anchor in
                guard isActive else { return [] }
                return [InstantTooltipData(id: id, text: text, anchor: anchor)]
            }
    }
}

/// View modifier that provides instant tooltip display on hover
struct InstantTooltipModifier: ViewModifier {
    let text: String
    @State private var isHovered = false
    @State private var tooltipID = UUID()
    @Environment(\.instantTooltipHostEnabled) private var hostEnabled

    func body(content: Content) -> some View {
        if hostEnabled {
            content
                .onHover { hovering in
                    isHovered = hovering
                }
                .background(InstantTooltipAnchorWriter(id: tooltipID, text: text, isActive: isHovered))
        } else {
            content
                .onHover { hovering in
                    isHovered = hovering
                }
                .overlay(alignment: .top) {
                    if isHovered {
                        InstantTooltipBubble(text: text)
                            .offset(y: -30)
                            .transition(.opacity.animation(InstantTooltipConstants.animation))
                            .zIndex(1000)
                    }
                }
                .zIndex(isHovered ? 1000 : 0)
        }
    }
}

private struct InstantTooltipHostModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .coordinateSpace(name: InstantTooltipConstants.coordinateSpaceName)
            .environment(\.instantTooltipHostEnabled, true)
            .overlayPreferenceValue(InstantTooltipPreferenceKey.self) { values in
                InstantTooltipOverlay(items: values)
            }
    }
}

private struct InstantTooltipOverlay: View {
    let items: [InstantTooltipData]

    var body: some View {
        let orderedItems = deduplicated(items)

        return GeometryReader { proxy in
            ZStack {
                ForEach(orderedItems) { item in
                    let frame = proxy[item.anchor]
                    PositionedTooltipBubble(
                        text: item.text,
                        anchorFrame: frame,
                        containerSize: proxy.size
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .zIndex(1000)
        .animation(InstantTooltipConstants.animation, value: orderedItems.map(\.id))
    }

    private func deduplicated(_ source: [InstantTooltipData]) -> [InstantTooltipData] {
        var latestByID: [UUID: InstantTooltipData] = [:]
        source.forEach { latestByID[$0.id] = $0 }
        var ordered: [InstantTooltipData] = []
        ordered.reserveCapacity(latestByID.count)
        for item in source {
            if let value = latestByID[item.id], !ordered.contains(where: { $0.id == item.id }) {
                ordered.append(value)
            }
        }
        return ordered
    }
}

private struct PositionedTooltipBubble: View {
    let text: String
    let anchorFrame: CGRect
    let containerSize: CGSize
    @State private var bubbleSize: CGSize = .zero

    var body: some View {
        InstantTooltipBubble(text: text)
            .background(
                GeometryReader { bubbleProxy in
                    Color.clear
                        .onAppear { updateSize(bubbleProxy.size) }
                        .onChange(of: bubbleProxy.size) { updateSize($0) }
                }
            )
            .position(x: xPosition, y: yPosition)
            .transition(.opacity.combined(with: .scale(scale: 0.98)))
    }

    private func updateSize(_ newSize: CGSize) {
        DispatchQueue.main.async {
            bubbleSize = newSize
        }
    }

    private var xPosition: CGFloat {
        guard bubbleSize.width > 0 else { return anchorFrame.midX }
        let minX = bubbleSize.width / 2 + InstantTooltipConstants.horizontalPadding
        let maxX = containerSize.width - bubbleSize.width / 2 - InstantTooltipConstants.horizontalPadding
        let clamped = min(max(anchorFrame.midX, minX), max(maxX, minX))
        return clamped
    }

    private var yPosition: CGFloat {
        guard bubbleSize.height > 0 else { return anchorFrame.minY }
        let target = anchorFrame.minY - InstantTooltipConstants.verticalSpacing - bubbleSize.height / 2
        let minimum = bubbleSize.height / 2 + InstantTooltipConstants.minimumTopInset
        return max(target, minimum)
    }
}

extension View {
    /// Displays an instant tooltip on hover
    /// - Parameter text: The tooltip text to display
    func instantTooltip(_ text: String) -> some View {
        self.modifier(InstantTooltipModifier(text: text))
    }

    /// Enables floating instant tooltips for the view hierarchy.
    func instantTooltipHost() -> some View {
        modifier(InstantTooltipHostModifier())
    }
}
