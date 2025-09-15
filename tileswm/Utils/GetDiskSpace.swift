import Foundation

func getDiskSpace() -> String {
    if let mainVolume = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil)?
        .first(where: { $0.path == "/" }) {
        do {
            let values = try mainVolume.resourceValues(forKeys: [.volumeAvailableCapacityKey])
            if let availableCapacity = values.volumeAvailableCapacity {
                return "\(availableCapacity / 1024 / 1024 / 1024) GB"
            }
        } catch { }
    }
    return "Unknown"
}
