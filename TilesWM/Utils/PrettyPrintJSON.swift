// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation

func prettyPrintJSON(_ data: Data) -> String? {
    let options: JSONSerialization.WritingOptions = [
        .prettyPrinted,
        .sortedKeys,
        .withoutEscapingSlashes
    ]

    guard let jsonObject = try? JSONSerialization.jsonObject(with: data),
          let prettyData = try? JSONSerialization.data(withJSONObject: jsonObject, options: options),
          let prettyString = String(data: prettyData, encoding: .utf8) else {
        return nil
    }

    return prettyString
}
