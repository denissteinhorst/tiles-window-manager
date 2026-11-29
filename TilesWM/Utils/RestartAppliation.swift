// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit

func restartApplication() {
    let url = URL(fileURLWithPath: Bundle.main.bundlePath)
    let configuration = NSWorkspace.OpenConfiguration()

    NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
        if let error = error {
            print("Error restarting app: \(error)")
        }
    }

    NSApp.terminate(nil)
}
