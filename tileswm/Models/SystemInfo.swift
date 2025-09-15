import Foundation

struct SystemInfo: Codable, Equatable, Identifiable {
    var id: UUID
    var app: AppInfo
    var device: DeviceInfo
    var os: OSInfo
    var currentDate: String
}

struct AppInfo: Codable, Equatable {
    var bundleId: String
    var version: String
    var buildNumber: String
    var executablePath: String
    var profiles: String
}

struct DeviceInfo: Codable, Equatable {
    var deviceModel: String
    var deviceName: String
    var cpuCount: String
    var cpuLoad: String
    var memoryTotal: String
    var memoryReserved: String
    var memoryCached: String
    var memoryUsed: String
    var memoryFree: String
    var diskSpaceAvail: String
    var screenResolution: String
}

struct OSInfo: Codable, Equatable {
    var macOSVersion: String
    var currentLocale: String
}
