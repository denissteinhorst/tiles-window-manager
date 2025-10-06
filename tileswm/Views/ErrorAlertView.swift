import SwiftUI

struct ErrorAlertView: View {
    @EnvironmentObject private var profileStore: ProfileStore
    // MARK: - Properties
    let error: Error
    let title: String
    let additionalInfo: String?
    @State private var showStackTrace = false
    @State private var showSystemInfo = false
    @State private var userComments: String = ""
    @State private var systemInfo: SystemInfo?
    @State private var isLoading = true

    // MARK: - Initializer
    public init(error: Error, title: String, additionalInfo: String? = nil) {
        self.error = error
        self.title = title
        self.additionalInfo = additionalInfo
    }

    private var systemInfoJSON: String {
        if let data = try? JSONEncoder().encode(systemInfo),
           let jsonObject = try? JSONSerialization.jsonObject(with: data),
           let prettyData = try? JSONSerialization.data(
               withJSONObject: jsonObject,
               options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
           ),
           let prettyString = String(data: prettyData, encoding: .utf8) {
            return prettyString
        }
        return "{}"
    }

    // MARK: - Logging
    private func logError() {
        print("🚨 Error Alert: \(title)")
        print("├─ Error: \(error.localizedDescription)")
        if let additionalInfo = additionalInfo {
            print("└─ Info: \(additionalInfo)")
        }
    }

    // MARK: - View Layout
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Error Header
            HStack(spacing: 12) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 40, height: 40)
                    .overlay(
                        Image(systemName: "exclamationmark.circle")
                            .foregroundColor(.white)
                    )

                VStack(alignment: .leading) {
                    Text("🟢TilesWM encountered an error")
                        .font(.headline)
                    Text(title)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }

            // Comments Section
            VStack(alignment: .leading, spacing: 8) {
                Text("🟢Comments")
                    .font(.headline)
                ScrollView {
                    TextEditor(text: $userComments)
                        .font(.body)
                        .frame(maxWidth: .infinity, minHeight: 100)
                }
                .frame(height: 120)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.gray, lineWidth: 1)
                )
                .overlay(
                    Group {
                        if userComments.isEmpty {
                            Text("🟢Provide any steps necessary to reproduce the problem.")
                                .foregroundColor(.gray)
                                .padding(8)
                        }
                    },
                    alignment: .topLeading
                )
            }
            .padding(.horizontal)

            // Error Section
            VStack(alignment: .leading, spacing: 8) {
                Text("🟢Error Information")
                    .font(.headline)
                ScrollView {
                    TextEditor(text: .constant(error.localizedDescription))
                        .font(.system(.body, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 100)
                        .disabled(true)
                }
                .frame(height: 120)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.gray, lineWidth: 1)
                )
            }
            .padding(.horizontal)

            // System Information Section
            VStack(alignment: .leading, spacing: 8) {
                Text("🟢System Information")
                    .font(.headline)
                ScrollView {
                    if isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 100)
                    } else {
                        TextEditor(text: .constant(systemInfoJSON))
                            .font(.system(.body, design: .monospaced))
                            .frame(maxWidth: .infinity, minHeight: 100)
                            .disabled(true)
                    }
                }
                .frame(height: 120)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.gray, lineWidth: 1)
                )
            }
            .padding(.horizontal)

            Spacer()

            // Action Buttons
            HStack {
                Spacer()
                Button("🟢OK") {
                    NSApplication.shared.keyWindow?.close()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(minWidth: 800, minHeight: 600)
        .background(HostingWindowFinder { window in
            window?.styleMask.insert(.resizable)
            window?.setContentSize(NSSize(width: 800, height: 600))
        })
        .task {
            isLoading = true
            // Access profiles directly from the store
            let currentProfile = profileStore.profiles.first
            systemInfo = await getSystemInfo(currentProfile: currentProfile)
            isLoading = false
            logError()
        }
        .onExitCommand {
            NSApplication.shared.keyWindow?.close()
        }
    }
}

// Helper view to access NSWindow
struct HostingWindowFinder: NSViewRepresentable {
    var callback: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            callback(view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
