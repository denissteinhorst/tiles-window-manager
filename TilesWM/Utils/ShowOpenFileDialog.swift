// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit
import UniformTypeIdentifiers

func showOpenFileDialog(
    title: String,
    message: String,
    allowedTypes: [UTType],
    completion: @escaping (URL?) -> Void
) {
    let openPanel = NSOpenPanel()
    openPanel.allowedContentTypes = allowedTypes
    openPanel.allowsMultipleSelection = false
    openPanel.canChooseDirectories = false
    openPanel.canChooseFiles = true
    openPanel.title = title
    openPanel.message = message

    NSApp.activate(ignoringOtherApps: true)
    DispatchQueue.main.async {
        // Do not force accessory if Settings window is visible (user expects Dock icon)
        let hasVisibleSettings = NSApp.windows.contains { $0.title == Theme.Window.settings.title && $0.isVisible }
        if !hasVisibleSettings && NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
        }
    }
    openPanel.beginSheetModal(for: NSApp.keyWindow!) { response in
        completion(response == .OK ? openPanel.url : nil)
    }
}
