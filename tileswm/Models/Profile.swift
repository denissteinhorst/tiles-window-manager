import Foundation

struct Profile: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var monitors: [Monitor]
    var isActive: Bool

    init(id: UUID = UUID(),
         name: String,
         monitors: [Monitor] = [],
         isActive: Bool = false) {
        self.id = id
        self.name = name
        self.monitors = monitors
        self.isActive = isActive
    }
}
