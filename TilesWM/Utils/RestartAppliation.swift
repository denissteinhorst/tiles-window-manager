import AppKit

func restartApplication() {
    let url = URL(fileURLWithPath: Bundle.main.bundlePath)
    let configuration = NSWorkspace.OpenConfiguration()

    NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
        if let error = error {
            print("Error restarting app: \(error)")
        }
    }

    NSApp.terminate(nil)
}
