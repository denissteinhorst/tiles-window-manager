// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit
import Combine

class CustomSliderCell: NSSliderCell {
    override func drawBar(inside aRect: NSRect, flipped: Bool) {
        let originalBarRect = self.barRect(flipped: flipped)
        let knobRect = self.knobRect(flipped: flipped)

        // Center the track vertically relative to the knob.
        var barRect = originalBarRect
        barRect.origin.y = knobRect.midY - originalBarRect.height / 2
        let radius = barRect.height / 2

        // Draw unfilled track.
        NSColor.systemGray.withAlphaComponent(0.3).setFill()
        let backgroundPath = NSBezierPath(roundedRect: barRect, xRadius: radius, yRadius: radius)
        backgroundPath.fill()

        // Filled track from the left until the knob center.
        var filledRect = barRect
        filledRect.size.width = knobRect.midX - barRect.origin.x

        // Use accent only when the window is key; otherwise, dim to indicate inactive state.
        let isKeyWindow = self.controlView?.window?.isKeyWindow ?? false
        if isKeyWindow {
            // Dynamic accent (avoids stale SwiftUI Color bridging caching)
            ColorStore.shared.accentNSColor.setFill()
        } else {
            // Dimmed fill to match inactive appearance (lose accent when unfocused)
            NSColor.systemGray.withAlphaComponent(0.45).setFill()
        }
        let filledPath = NSBezierPath(roundedRect: filledRect, xRadius: radius, yRadius: radius)
        filledPath.fill()
    }

    override func drawKnob(_ knobRect: NSRect) {
        // Reduce the knob size by 2pt.
        let adjustedDiameter = min(knobRect.width, knobRect.height) - 3.0
        let squareKnobRect = NSRect(
            x: knobRect.midX - adjustedDiameter / 2,
            y: knobRect.midY - adjustedDiameter / 2,
            width: adjustedDiameter,
            height: adjustedDiameter
        )

        // Determine appearance and active state.
        let appearance = self.controlView?.effectiveAppearance
        let isDarkMode = appearance?.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let isActive = self.isHighlighted

        let fillColor: NSColor
        let borderColor: NSColor

        if isDarkMode {
            // Dark mode colors.
            fillColor = isActive ? NSColor(hexString: "#B6B6B6") : NSColor(hexString: "#9E9D9D")
            borderColor = NSColor(hexString: "#6B6B6B")
        } else {
            // Light mode colors.
            fillColor = isActive ? NSColor(hexString: "#F0F0F0") : NSColor(hexString: "#FFFFFF")
            borderColor = NSColor(hexString: "#E2E2E2")
        }

        // Draw the round knob.
        let knobPath = NSBezierPath(ovalIn: squareKnobRect)
        fillColor.setFill()
        knobPath.fill()
        borderColor.setStroke()
        knobPath.lineWidth = 1
        knobPath.stroke()
    }
}

struct SystemSlider: NSViewRepresentable {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var onEditingChanged: (Bool) -> Void
    var onValueChanged: (Double) -> Void  // Add this new closure

    class SliderView: NSSlider {
        var onEditingChanged: ((Bool) -> Void)?
        var isCurrentlyEditing = false
        var valueDidChange: ((Double) -> Void)?

        override func mouseDown(with event: NSEvent) {
            isCurrentlyEditing = true
            onEditingChanged?(true)
            super.mouseDown(with: event)
        }

        override func mouseUp(with event: NSEvent) {
            if isCurrentlyEditing {
                // Round to two decimal places and clamp between 0 and 1
                let roundedValue = (self.doubleValue * 100).rounded() / 100
                let clampedValue = max(0, min(1, roundedValue))
                self.doubleValue = clampedValue

                valueDidChange?(clampedValue)  // Ensure this is called
                isCurrentlyEditing = false
                onEditingChanged?(false)
            }
            super.mouseUp(with: event)
        }
    }

    class Coordinator: NSObject {
        var parent: SystemSlider
        var timer: Timer?

        init(_ parent: SystemSlider) {
            self.parent = parent
        }

        @objc func valueChanged(_ sender: NSSlider) {
            let roundedValue = (sender.doubleValue * 100).rounded() / 100
            let clampedValue = max(0, min(1, roundedValue))

            if let sliderView = sender as? SliderView {
                // Only trigger the value changed callback when editing is complete
                if !sliderView.isCurrentlyEditing {
                    parent.value = clampedValue
                    parent.onValueChanged(clampedValue)
                } else {
                    // Just update the binding during dragging
                    parent.value = clampedValue
                }
            }
        }

        func startMonitoring(_ slider: SliderView) {
            // Cancel any existing timer
            timer?.invalidate()

            // Create a timer that regularly checks the slider value during dragging
            timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self, weak slider] _ in
                guard let self = self, let slider = slider else { return }

                // Use our custom isCurrentlyEditing flag instead of non-existent properties
                if slider.isCurrentlyEditing {
                    let roundedValue = (slider.doubleValue * 100).rounded() / 100
                    let clampedValue = max(0, min(1, roundedValue))
                    self.parent.value = clampedValue
                }
            }
        }

        func stopMonitoring() {
            timer?.invalidate()
            timer = nil
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> SliderView {
        // Create the slider with target/action for value changes
        let slider = SliderView()
        slider.minValue = range.lowerBound
        slider.maxValue = range.upperBound
        slider.altIncrementValue = step
        slider.doubleValue = value
        slider.onEditingChanged = onEditingChanged

        // CRUCIAL: Set isContinuous to ensure we get updates during dragging
        slider.isContinuous = true

        // Set the target/action for value changes
        slider.target = context.coordinator
        slider.action = #selector(Coordinator.valueChanged(_:))

        // Set up our custom cell for appearance
        let customCell = CustomSliderCell()
        customCell.minValue = range.lowerBound
        customCell.maxValue = range.upperBound
        customCell.altIncrementValue = step
        customCell.controlSize = .regular
        slider.cell = customCell

        // Add valueDidChange handler
        slider.valueDidChange = { newValue in
            context.coordinator.valueChanged(slider)
        }

        // Start monitoring for changes - ensure correct type is passed
        context.coordinator.startMonitoring(slider)

        return slider
    }

    func updateNSView(_ nsView: SliderView, context: Context) {
        // Only update from binding if not being edited
        if !nsView.isCurrentlyEditing && abs(nsView.doubleValue - value) > 0.0001 {
            nsView.doubleValue = value
        }
        // Redraw bar to reflect accent color changes immediately
        nsView.setNeedsDisplay(nsView.bounds)
    }

    static func dismantleNSView(_ nsView: SliderView, coordinator: Coordinator) {
        // Clean up when view is removed
        coordinator.stopMonitoring()
    }
}

struct rangeSlider: View {
    @Binding var value: Double
    var debugStore: DebugStore
    var range: ClosedRange<Double>
    var step: Double
    var leadingIcon: String?
    var trailingIcon: String?
    var format: String
    var unit: String?

    // Track editing state only
    @State private var isEditing = false
    @ObservedObject private var colorStore = ColorStore.shared
    @State private var accentVersion: Int = 0
    @State private var isAppActive: Bool = NSApplication.shared.isActive

    init(
        debugStore: DebugStore,
        value: Binding<Double>,
        range: ClosedRange<Double> = 0...1.0,
        step: Double = 0.01,
        leadingIcon: String? = "hare.fill",
        trailingIcon: String? = "tortoise.fill",
        format: String = "%.2f",
        unit: String? = "seconds"
    ) {
        self.debugStore = debugStore
        self._value = value
        self.range = range
        self.step = step
        self.leadingIcon = leadingIcon
        self.trailingIcon = trailingIcon
        self.format = format
        self.unit = unit
    }

    private var currentValue: Double {
        return value
    }

    // Format the displayed value
    var formattedValue: String {
        if let unit = unit {
            return "\(String(format: format, currentValue)) \(unit)"
        }
        return String(format: format, currentValue)
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                if let leadingIcon = leadingIcon {
                    Image(systemName: leadingIcon)
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                }

                // Directly bind to the external value - this is key!
                SystemSlider(
                    value: $value,
                    range: range,
                    step: step,
                    onEditingChanged: { editing in
                        isEditing = editing
                    },
                    onValueChanged: { newValue in
                        // Removed debug message from here since it's handled in SettingsInputSection
                    }
                )
                .frame(height: 20)
                .id(accentVersion) // force recreate when accent changes

                if let trailingIcon = trailingIcon {
                    Image(systemName: trailingIcon)
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                }
            }

            HStack {
                Spacer()
                Text(formattedValue)
                    .monospacedDigit()
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .onReceive(colorStore.$accentColor) { _ in
            // Increment to rebuild underlying NSView for immediate color update
            accentVersion &+= 1
        }
        // Rebuild/redraw when app activation changes so slider loses accent when unfocused
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isAppActive = true
            accentVersion &+= 1
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            isAppActive = false
            accentVersion &+= 1
        }
    }
}
