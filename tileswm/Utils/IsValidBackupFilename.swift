import Foundation

func isValidBackupFilename(_ filename: String) -> Bool {
    let pattern = #"tileswm-backup-\d{4}-\d{2}-\d{2}-\d{2}-\d{2}-\d{2}\.json"#
    return filename.range(of: pattern, options: .regularExpression) != nil
}
