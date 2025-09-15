import Foundation
import UniformTypeIdentifiers

class BackupService {
    static let shared = BackupService()
    private let debugStore: DebugStore

    private init() {
        self.debugStore = DebugStore.shared
    }

    func backup(profiles: [Profile], completion: @escaping (Bool, String) -> Void) {
        guard let jsonData = try? JSONEncoder().encode(profiles),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            completion(false, "Backup Failed! Could not encode profiles")

            self.debugStore.addMessage(
                source: "BackupService",
                message: "Backup Failed! Could not encode profiles",
                group: "Error"
            )
            return
        }

        showSaveFileDialog(
            defaultFilename: generateBackupFilename(),
            allowedTypes: [.json]
        ) { url in
            guard let url = url else { return }
            do {
                try jsonString.write(to: url, atomically: true, encoding: .utf8)
                completion(true, "Profile data has been backed up successfully.")
                self.debugStore.addMessage(
                    source: "BackupService",
                    message: "Profile data has been backed up successfully",
                    group: "Informal"
                )
            } catch {
                completion(false, error.localizedDescription)
            }
        }
    }

    func restore(completion: @escaping (Result<[Profile], Error>) -> Void) {
        showOpenFileDialog(
            title: "Select TilesWM Backup File",
            message: "Choose a TilesWM backup file to restore",
            allowedTypes: [UTType(filenameExtension: "json")!]
        ) { url in
            guard let url = url else { return }

            do {
                let data = try Data(contentsOf: url)
                let profiles = try JSONDecoder().decode([Profile].self, from: data)
                completion(.success(profiles))
                self.debugStore.addMessage(
                    source: "BackupService",
                    message: "Profile data has been restored successfully",
                    group: "Informal"
                )
            } catch {
                completion(.failure(error))
                self.debugStore.addMessage(
                    source: "BackupService",
                    message: "Restore Failed: \(error.localizedDescription)",
                    group: "Informal"
                )
            }
        }
    }

    private func generateBackupFilename() -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd-HH-mm-ss"
        return "tileswm-backup-\(dateFormatter.string(from: Date())).json"
    }
}
