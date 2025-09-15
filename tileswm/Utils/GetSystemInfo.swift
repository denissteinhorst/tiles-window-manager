import Foundation
import Darwin

func getSystemInfo(currentProfile: Profile?) async -> SystemInfo {
    let bundle = Bundle.main
    let appInfo = AppInfo(
        bundleId: bundle.bundleIdentifier ?? "Unknown",
        version: bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown",
        buildNumber: bundle.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown",
        executablePath: bundle.executablePath ?? "Unknown",
        profiles: getProfileInfo(currentProfile)
    )

    var size = 0
    sysctlbyname("hw.model", nil, &size, nil, 0)
    var machine = [CChar](repeating: 0, count: size)
    sysctlbyname("hw.model", &machine, &size, nil, 0)

    let memInfo = getLoadInformation()
    let physicalMemory = Double(ProcessInfo.processInfo.physicalMemory)
    let memoryTotal = physicalMemory / 1024 / 1024 / 1024
    let screenResolution = (try? getScreenResolution()) ?? "Unknown"

    let deviceInfo = DeviceInfo(
        deviceModel: String(cString: machine),
        deviceName: Host.current().localizedName ?? "Unknown",
        cpuCount: "\(ProcessInfo.processInfo.processorCount) CPUs",
        cpuLoad: String(format: "%.1f%%", memInfo.cpu * 100),
        memoryTotal: String(format: "%.1f GB", memoryTotal),
        memoryReserved: String(format: "%.1f GB", memInfo.memoryReserved),
        memoryCached: String(format: "%.1f GB", memInfo.memoryCached),
        memoryUsed: String(format: "%.1f GB", memInfo.memoryUsed),
        memoryFree: String(format: "%.1f GB", memInfo.memoryFree),
        diskSpaceAvail: getDiskSpace(),
        screenResolution: screenResolution
    )

    let osInfo = OSInfo(
        macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
        currentLocale: Locale.current.identifier
    )

    let dateFormatter = DateFormatter()
    dateFormatter.dateStyle = .full
    dateFormatter.timeStyle = .full

    return SystemInfo(
        id: UUID(),
        app: appInfo,
        device: deviceInfo,
        os: osInfo,
        currentDate: dateFormatter.string(from: Date())
    )
}
