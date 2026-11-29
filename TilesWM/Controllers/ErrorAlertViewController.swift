// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import SwiftUI
import AppKit

class ErrorAlertViewController {
    static let shared = ErrorAlertViewController()

    private init() {}

    func showError(error: Error, title: String, additionalInfo: String? = nil) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = "\(error.localizedDescription)\n\(additionalInfo ?? "")"
            alert.alertStyle = .critical
            alert.addButton(withTitle: LocalizationService.shared.string("common.buttons.ok"))
            alert.runModal()
        }
    }
}
