// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation

struct Profile: Identifiable, Codable, Equatable {
    static let maxNameLength = 25

    let id: UUID
    var name: String
    var monitors: [Monitor]
    var isActive: Bool
    // Order / position in list (lower first). Added for manual reordering support.
    var order: Int
    /// Opacity for editor overlay background (0-1). Only applied in overlay mode.
    var overlayOpacity: Double
    // Opacity for tile highlight fill in overlay mode (default matches previous fixed 0.18 gap to full border 1.0)
    var tileOverlayOpacity: Double
    /// Optional per-profile utility key override (nil -> use global setting)
    var utilityKeyOverride: UtilityKey?
    /// Optional per-profile accent color override (nil -> use global setting)
    var accentColorOverride: AccentColorPreference?

    init(id: UUID = UUID(),
         name: String,
         monitors: [Monitor] = [],
         isActive: Bool = false,
         order: Int = 0,
         overlayOpacity: Double = 0.25,
         tileOverlayOpacity: Double = 0.18,
         utilityKeyOverride: UtilityKey? = nil,
         accentColorOverride: AccentColorPreference? = nil) {
        self.id = id
        self.name = Self.clampedName(name)
        self.monitors = monitors
        self.isActive = isActive
        self.order = order
        self.overlayOpacity = overlayOpacity
        self.tileOverlayOpacity = tileOverlayOpacity
        self.utilityKeyOverride = utilityKeyOverride
        self.accentColorOverride = accentColorOverride
    }

    // MARK: - Codable (custom to remain backward compatible with existing stored profiles)
    enum CodingKeys: String, CodingKey {
        case id, name, monitors, isActive, order, overlayOpacity, tileOverlayOpacity, utilityKeyOverride, accentColorOverride
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        let rawName = try container.decode(String.self, forKey: .name)
        self.name = Self.clampedName(rawName)
        self.monitors = try container.decodeIfPresent([Monitor].self, forKey: .monitors) ?? []
        self.isActive = try container.decodeIfPresent(Bool.self, forKey: .isActive) ?? false
        self.order = try container.decodeIfPresent(Int.self, forKey: .order) ?? 0 // will be normalized after load
        self.overlayOpacity = try container.decodeIfPresent(Double.self, forKey: .overlayOpacity) ?? 0.25
        self.tileOverlayOpacity = try container.decodeIfPresent(Double.self, forKey: .tileOverlayOpacity) ?? 0.18
        self.utilityKeyOverride = try container.decodeIfPresent(UtilityKey.self, forKey: .utilityKeyOverride)
        self.accentColorOverride = try container.decodeIfPresent(AccentColorPreference.self, forKey: .accentColorOverride)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(monitors, forKey: .monitors)
        try container.encode(isActive, forKey: .isActive)
        try container.encode(order, forKey: .order)
        try container.encode(overlayOpacity, forKey: .overlayOpacity)
        try container.encode(tileOverlayOpacity, forKey: .tileOverlayOpacity)
        try container.encodeIfPresent(utilityKeyOverride, forKey: .utilityKeyOverride)
        try container.encodeIfPresent(accentColorOverride, forKey: .accentColorOverride)
    }

    static func clampedName(_ name: String) -> String {
        guard name.count > maxNameLength else { return name }
        return String(name.prefix(maxNameLength))
    }
}
