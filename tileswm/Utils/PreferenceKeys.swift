import SwiftUI

// Shared preference keys for layout measurements
public struct AvailableWidthKey: PreferenceKey {
    public static var defaultValue: CGFloat = 0
    public static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

public struct QuickStepHeightKey: PreferenceKey {
    public static var defaultValue: CGFloat = 0
    public static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let candidate = nextValue()
        guard candidate > 0 else { return }
        value = max(value, candidate)
    }
}
