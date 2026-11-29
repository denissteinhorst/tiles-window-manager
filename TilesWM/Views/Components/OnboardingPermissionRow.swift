// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI

/// OnboardingPermissionRow presents a single permission call-to-action with status, help, and skip handling.
struct OnboardingPermissionRow: View {
    enum Status: Equatable {
        case pending
        case complete
        case skipped
    }

    struct Model: Identifiable, Equatable {
        let id: String
        let status: Status
        let pendingText: String
        let completeText: String
        let skippedText: String
        let buttonTitle: String
        let helpText: String
        let buttonDisabled: Bool
        let onAction: () -> Void
        let onSkip: (() -> Void)?
        let skipButtonDisabled: Bool

        init(
            id: String,
            status: Status,
            pendingText: String,
            completeText: String,
            skippedText: String = "",
            buttonTitle: String,
            helpText: String,
            buttonDisabled: Bool,
            onAction: @escaping () -> Void,
            onSkip: (() -> Void)? = nil,
            skipButtonDisabled: Bool = false
        ) {
            self.id = id
            self.status = status
            self.pendingText = pendingText
            self.completeText = completeText
            self.skippedText = skippedText
            self.buttonTitle = buttonTitle
            self.helpText = helpText
            self.buttonDisabled = buttonDisabled
            self.onAction = onAction
            self.onSkip = onSkip
            self.skipButtonDisabled = skipButtonDisabled
        }

        // Equatable implementation comparing all display properties (excluding closures)
        static func == (lhs: Model, rhs: Model) -> Bool {
            lhs.id == rhs.id &&
            lhs.status == rhs.status &&
            lhs.pendingText == rhs.pendingText &&
            lhs.completeText == rhs.completeText &&
            lhs.skippedText == rhs.skippedText &&
            lhs.buttonTitle == rhs.buttonTitle &&
            lhs.helpText == rhs.helpText &&
            lhs.buttonDisabled == rhs.buttonDisabled &&
            lhs.skipButtonDisabled == rhs.skipButtonDisabled &&
            (lhs.onSkip != nil) == (rhs.onSkip != nil)
        }
    }

    let accent: Color
    let model: Model

    @ObservedObject private var localizationService = LocalizationService.shared

    private var iconConfiguration: (name: String, color: Color) {
        switch model.status {
        case .complete:
            return ("checkmark.circle.fill", .green)
        case .pending:
            return ("xmark.circle.fill", .red)
        case .skipped:
            return ("checkmark.circle.badge.xmark", Color.gray.opacity(0.8))
        }
    }

    private var displayText: String {
        switch model.status {
        case .complete:
            return model.completeText
        case .pending:
            return model.pendingText
        case .skipped:
            return model.skippedText.isEmpty ? model.pendingText : model.skippedText
        }
    }

    private var primaryTint: Color {
        switch model.status {
        case .complete:
            return accent.opacity(0.45)
        case .skipped:
            return accent.opacity(0.35)
        case .pending:
            return accent
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Image(systemName: iconConfiguration.name)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(iconConfiguration.color)
                .accessibilityHidden(true)

            HStack(spacing: 4) {
                Text(displayText)
                    .font(.system(size: 13, weight: .semibold))

                Image(systemName: "questionmark.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .instantTooltip(model.helpText)
                    .onHover { isHovered in
                        if isHovered {
                            NSCursor.pointingHand.push()
                        } else {
                            NSCursor.pop()
                        }
                    }
            }
            .padding(.leading, 8)

            Spacer(minLength: 12)

            HStack(spacing: 6) {
                Button(model.buttonTitle) {
                    model.onAction()
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .tint(primaryTint)
                .disabled(model.buttonDisabled)
                .transaction { transaction in
                    transaction.animation = nil
                }

                if let skipAction = model.onSkip, model.status == .pending {
                    Button(localizationService.string("common.buttons.skip")) {
                        skipAction()
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.mini)
                    .tint(accent.opacity(0.55))
                    .disabled(model.skipButtonDisabled)
                    .help("Skip this step for now")
                    .transaction { transaction in
                        transaction.animation = nil
                    }
                }
            }
        }
        .padding(.vertical, 0)
        .transaction { transaction in
            transaction.animation = nil
        }
    }
}
