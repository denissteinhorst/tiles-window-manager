// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

/// OnboardingCompletionScreen presents the final celebratory card once onboarding tasks are complete.
struct OnboardingCompletionScreen: View {
    let accent: Color
    let onPrimaryAction: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            completionCard

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 28)
        .padding(.vertical, 18)
        .transition(.opacity.combined(with: .scale))
    }

    private var completionCard: some View {
        VStack(spacing: 18) {
            celebrationBadge

            VStack(spacing: 8) {
                Text(LocalizationService.shared.string("onboarding.completion.title"))
                    .font(.system(size: 27, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)

                Text(LocalizationService.shared.string("onboarding.completion.subtitle"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)

            Divider()
                .padding(.top, 2)

            VStack(spacing: 8) {
                supportCallout(
                    icon: "sparkles",
                    prefix: LocalizationService.shared.string("onboarding.completion.help_prefix"),
                    linkTitle: LocalizationService.shared.string("onboarding.completion.help_link"),
                    link: "https://denissteinhorst.github.io/tiles-window-manager/",
                    suffix: LocalizationService.shared.string("onboarding.completion.help_suffix")
                )

                supportCallout(
                    icon: "person.2.fill",
                    prefix: LocalizationService.shared.string("onboarding.completion.feedback_prefix"),
                    linkTitle: LocalizationService.shared.string("onboarding.completion.feedback_link"),
                    link: "https://github.com/denissteinhorst/tiles-window-manager/issues",
                    suffix: LocalizationService.shared.string("onboarding.completion.feedback_suffix")
                )
            }

            footnote

            Button(LocalizationService.shared.string("onboarding.completion.start_button")) {
                onPrimaryAction()
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(accent)
            .keyboardShortcut(.defaultAction)
            .padding(.top, 6)
        }
        .padding(.vertical, 22)
        .padding(.horizontal, 26)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(accent.opacity(0.18), lineWidth: 1.2)
        )
        .overlay(celebrationHalo, alignment: .top)
        .shadow(color: accent.opacity(0.18), radius: 32, x: 0, y: 24)
        .frame(maxWidth: min(680, Theme.Window.onboarding.width - 90))
    }

    private var celebrationBadge: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(accent.opacity(0.28), lineWidth: 1)
                .frame(width: 118, height: 118)
                .blur(radius: 10)
                .opacity(0.8)

            appIconImage
                .frame(width: 108, height: 108)
                .shadow(color: accent.opacity(0.25), radius: 18, x: 0, y: 12)
        }
        .frame(width: 150, height: 150)
    }

    private var celebrationHalo: some View {
        Circle()
            .fill(accent.opacity(0.12))
            .frame(width: 200, height: 200)
            .blur(radius: 70)
            .offset(y: -96)
            .allowsHitTesting(false)
    }

    private func supportCallout(
        icon: String,
        prefix: String,
        linkTitle: String,
        link: String,
        suffix: String
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(accent.opacity(0.12))
                .frame(width: 34, height: 34)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(accent)
                )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(prefix)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    Button {
                        openURL(link)
                    } label: {
                        Text(linkTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                            .underline()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
                    .onHover(perform: updateCursor)
                }

                Text(suffix)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(accent.opacity(0.10), lineWidth: 1)
        )
    }

    private func openURL(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    private func updateCursor(_ hovering: Bool) {
        if hovering {
            NSCursor.pointingHand.push()
        } else {
            NSCursor.pop()
        }
    }

    private var footnote: some View {
        Text(LocalizationService.shared.string("onboarding.completion.footnote"))
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .lineSpacing(1.5)
            .padding(.top, 6)
            .padding(.horizontal, 20)
    }

    private var appIconImage: some View {
        let iconName = colorScheme == .dark ? "TilesWmAppIcon_dark" : "TilesWmAppIcon_light"
        let icon = NSImage(named: iconName)
            ?? NSImage(named: "TilesWmAppIcon")
            ?? NSApplication.shared.applicationIconImage
            ?? NSImage(size: NSSize(width: 512, height: 512))

        return Image(nsImage: icon)
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 10, x: 0, y: 6)
    }
}
