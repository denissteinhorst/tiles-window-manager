import SwiftUI

// Animated Apple-like magic glow used for active states
struct MagicGlow: View {
    let cornerRadius: CGFloat
    let color: Color
    @State private var animate: Bool = false

    var body: some View {
        let progress = animate ? 1.0 : 0.0
        return ZStack {
            // Base stroke (matches box radius exactly)
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(color.opacity(0.85), lineWidth: 1.2)

            // Inner soft glow
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(color.opacity(0.45 + 0.40 * progress), lineWidth: 3)
                .blur(radius: 7 + 8 * progress)
                .blendMode(.plusLighter)

            // Outer halo
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(color.opacity(0.26 + 0.36 * progress), lineWidth: 6)
                .blur(radius: 14 + 15 * progress)
                .blendMode(.plusLighter)
        }
        .compositingGroup()
        .onAppear { animate = true }
        .onDisappear { animate = false }
        .animation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true), value: animate)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// Running highlight that travels around the border
struct RunningBorderGlow: View {
    let cornerRadius: CGFloat
    let color: Color
    @State private var phase: CGFloat = 0

    var body: some View {
        // Dotted stroke achieved via very short dash length and round caps
        let dotLength: CGFloat = 0.001   // effectively a point, rendered as a round cap "dot"
        let gapLength: CGFloat = 4       // tighter spacing between dots for near-continuous train
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .stroke(
                color.opacity(0.95),
                style: StrokeStyle(
                    lineWidth: 2.0,     // smaller dots via thinner stroke
                    lineCap: .round,
                    dash: [dotLength, gapLength],
                    dashPhase: phase
                )
            )
            .shadow(color: color.opacity(0.45), radius: 8)
            .shadow(color: color.opacity(0.25), radius: 16)
            .blendMode(.plusLighter)
            .onAppear {
                // Move the dot train around the path continuously (slower and smoother)
                withAnimation(.linear(duration: 3.0).repeatForever(autoreverses: false)) {
                    phase = -(dotLength + gapLength) * 8 // fewer steps per cycle for calmer motion
                }
            }
            .onDisappear { phase = 0 }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
