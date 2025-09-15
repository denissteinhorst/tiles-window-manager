import AppKit
import UniformTypeIdentifiers

func showSaveFileDialog(
    defaultFilename: String,
    allowedTypes: [UTType],
    completion: @escaping (URL?) -> Void
) {
    let savePanel = NSSavePanel()
    savePanel.nameFieldStringValue = defaultFilename
    savePanel.allowedContentTypes = allowedTypes
    savePanel.canCreateDirectories = true

    savePanel.beginSheetModal(for: NSApp.keyWindow!) { response in
        completion(response == .OK ? savePanel.url : nil)
    }
}
