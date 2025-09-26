import Foundation

struct Profile: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var monitors: [Monitor]
    var isActive: Bool
    // Order / position in list (lower first). Added for manual reordering support.
    var order: Int
    // New preferences (per profile)
    var accentColorPreference: AccentColorPreference
    /// Opacity for editor overlay background (0-1). Only applied in overlay mode.
    var overlayOpacity: Double
    // Opacity for tile highlight fill in overlay mode (default matches previous fixed 0.18 gap to full border 1.0)
    var tileOverlayOpacity: Double

    init(id: UUID = UUID(),
         name: String,
         monitors: [Monitor] = [],
         isActive: Bool = false,
         order: Int = 0,
         accentColorPreference: AccentColorPreference = .system,
         overlayOpacity: Double = 0.25,
         tileOverlayOpacity: Double = 0.18) {
        self.id = id
        self.name = name
        self.monitors = monitors
        self.isActive = isActive
        self.order = order
        self.accentColorPreference = accentColorPreference
        self.overlayOpacity = overlayOpacity
        self.tileOverlayOpacity = tileOverlayOpacity
    }

    // MARK: - Codable (custom to remain backward compatible with existing stored profiles)
    enum CodingKeys: String, CodingKey {
        case id, name, monitors, isActive, order, accentColorPreference, overlayOpacity, tileOverlayOpacity
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.monitors = try container.decodeIfPresent([Monitor].self, forKey: .monitors) ?? []
        self.isActive = try container.decodeIfPresent(Bool.self, forKey: .isActive) ?? false
        self.order = try container.decodeIfPresent(Int.self, forKey: .order) ?? 0 // will be normalized after load
        self.accentColorPreference = try container.decodeIfPresent(AccentColorPreference.self, forKey: .accentColorPreference) ?? .system
        self.overlayOpacity = try container.decodeIfPresent(Double.self, forKey: .overlayOpacity) ?? 0.25
        self.tileOverlayOpacity = try container.decodeIfPresent(Double.self, forKey: .tileOverlayOpacity) ?? 0.18
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(monitors, forKey: .monitors)
        try container.encode(isActive, forKey: .isActive)
        try container.encode(order, forKey: .order)
        try container.encode(accentColorPreference, forKey: .accentColorPreference)
        try container.encode(overlayOpacity, forKey: .overlayOpacity)
        try container.encode(tileOverlayOpacity, forKey: .tileOverlayOpacity)
    }
}
