// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

/// Small reusable SF Symbol icon that highlights on hover and shows a tooltip.
struct HoverableIcon: View {
    let systemName: String
    let tooltip: String
    let color: Color
    @State private var isHovered = false

    var body: some View {
        Image(systemName: systemName)
            .foregroundColor(isHovered ? .white : color)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(isHovered ? ColorStore.shared.accentColor : Color.clear)
                    .padding(-4)
            )
            .padding(4)
            .onHover { hovering in
                isHovered = hovering
            }
            .instantTooltip(tooltip)
            .contentShape(Rectangle())
            .accessibilityLabel(Text(tooltip))
    }
}
