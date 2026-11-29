// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct AboutView: View {
    @ObservedObject private var profileController: ProfileListViewController
    private let appVersion: String
    private let productUrl: URL
    private let feedbackUrl: URL

    init(profileController: ProfileListViewController) {
        self.profileController = profileController
        self.appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        self.productUrl = URL(string: "https://denissteinhorst.github.io/tiles-window-manager/")!
        self.feedbackUrl = URL(string: "https://github.com/denissteinhorst/tiles-window-manager/issues")!
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            AppIcon()
                .padding(.bottom, 12)

            AppTitle()
                .padding(.bottom, 3)

            VersionInfo(version: appVersion)
                .padding(.bottom, 16)

            Divider()
                .padding(.horizontal, 40)
                .padding(.bottom, 14)

            ProductLinks(productUrl: productUrl, feedbackUrl: feedbackUrl)
                .padding(.bottom, 14)

            CopyrightInfo()

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .standardWindowStyle(width: 340, height: 400)
        .accentColor(ColorStore.shared.accentColor)
        .tint(ColorStore.shared.accentColor)
    }
}

private struct AppIcon: View {
    @Environment(\.colorScheme) private var colorScheme

    private var iconAssetName: String {
        colorScheme == .dark ? "TilesWmAppIcon_dark" : "TilesWmAppIcon_light"
    }

    var body: some View {
        let icon: NSImage = NSImage(named: iconAssetName)
            ?? NSImage(named: "TilesWmAppIcon")
            ?? NSApplication.shared.applicationIconImage
            ?? NSImage(size: NSSize(width: 128, height: 128))

        Image(nsImage: icon)
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .aspectRatio(1, contentMode: .fit)
            .frame(width: 120, height: 120)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 10, x: 0, y: 5)
    }
}

private struct AppTitle: View {
    var body: some View {
        Text("TilesWM")
            .font(.system(size: 28, weight: .semibold, design: .default))
            .foregroundColor(.primary)
    }
}

private struct VersionInfo: View {
    let version: String

    var body: some View {
        Text(LocalizationService.shared.string("about.version", version))
            .font(.system(size: 13, weight: .regular))
            .foregroundColor(.secondary)
    }
}

private struct ProductLinks: View {
    let productUrl: URL
    let feedbackUrl: URL

    var body: some View {
        VStack(spacing: 8) {
            Text(LocalizationService.shared.string("about.product_support"))
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)

            VStack(spacing: 6) {
                Link(destination: productUrl) {
                    Text(LocalizationService.shared.string("about.product_homepage"))
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(.accentColor)
                }
                .buttonStyle(.plain)
                .onHoverShowPointer()

                Link(destination: feedbackUrl) {
                    Text(LocalizationService.shared.string("about.feedback_hub"))
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(.accentColor)
                }
                .buttonStyle(.plain)
                .onHoverShowPointer()
            }
        }
    }
}

private struct CopyrightInfo: View {
    private let licenseUrl = URL(string: "https://github.com/denissteinhorst/tiles-window-manager/blob/main/LICENSE")!

    var body: some View {
        VStack(spacing: 2) {
            Text(verbatim: "© 2025–2026 Denis Steinhorst")
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(.secondary)

            Text(verbatim: "Free software under GPL-3.0-or-later, without any warranty.")
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(.secondary.opacity(0.7))

            Link(destination: licenseUrl) {
                Text(verbatim: "License")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundColor(.accentColor)
            }
            .buttonStyle(.plain)
            .onHoverShowPointer()
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
    }
}
