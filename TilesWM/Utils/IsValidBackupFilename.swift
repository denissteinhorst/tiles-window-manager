// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation

func isValidBackupFilename(_ filename: String) -> Bool {
    let pattern = #"tileswm-backup-\d{4}-\d{2}-\d{2}-\d{2}-\d{2}-\d{2}\.json"#
    return filename.range(of: pattern, options: .regularExpression) != nil
}
