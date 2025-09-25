import AppKit
import UniformTypeIdentifiers

func showOpenFileDialog(
    title: String,
    message: String,
    allowedTypes: [UTType],
    completion: @escaping (URL?) -> Void
) {
    let openPanel = NSOpenPanel()
    openPanel.allowedContentTypes = allowedTypes
    openPanel.allowsMultipleSelection = false
    openPanel.canChooseDirectories = false
    openPanel.canChooseFiles = true
    openPanel.title = title
    openPanel.message = message

    NSApp.activate(ignoringOtherApps: true)
    DispatchQueue.main.async {
        if NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
        }
    }
    openPanel.beginSheetModal(for: NSApp.keyWindow!) { response in
        completion(response == .OK ? openPanel.url : nil)
    }
}
