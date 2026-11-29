// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation

struct DebugMessage: Identifiable, Codable, Equatable {
    let id: UUID
    var session: String
    var source: String
    var message: String
    var group: String
    var date: Date

    init(
        id: UUID = UUID(),
        session: String,
        source: String,
        message: String,
        group: String,
        date: Date
    ) {
        self.id = id
        self.session = session
        self.source = source
        self.message = message
        self.group = group
        self.date = date
    }
}
