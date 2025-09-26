import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct AboutView: View {
    @ObservedObject private var profileController: ProfileListViewController
    private let appVersion: String
    private let githubURL: URL

    init(profileController: ProfileListViewController) {
        self.profileController = profileController
        self.appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        self.githubURL = URL(string: "https://github.com/denissteinhorst/tileswm")!
    }

    var body: some View {
        VStack(spacing: 8) {
            AppIcon()
            AppTitle()
            VersionInfo(version: appVersion)
            GitHubLink(url: githubURL)
            CopyrightInfo()
        }
        .standardWindowStyle(width: 320, height: 320)
        .accentColor(ColorStore.shared.accentColor)
        .tint(ColorStore.shared.accentColor)
    }
}

private struct AppIcon: View {
    var body: some View {
        Image(systemName: "square.grid.2x2")
            .font(.system(size: 100))
            .foregroundColor(.accentColor)
            .padding(.bottom, 4)
    }
}

private struct AppTitle: View {
    var body: some View {
        Text("TilesWM")
            .font(.system(size: 32))
            .foregroundColor(.primary)
    }
}

private struct VersionInfo: View {
    let version: String

    var body: some View {
        Text("Window Manager v\(version)")
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(.secondary)
    }
}

private struct GitHubLink: View {
    let url: URL

    var body: some View {
        Link("GitHub Repository", destination: url)
            .font(.system(size: 14))
            .foregroundColor(.accentColor)
            .padding(.top, 8)
            .onHoverShowPointer()
    }
}

private struct CopyrightInfo: View {
    private var currentYear: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .none
        return formatter.string(from: Calendar.current.component(.year, from: Date()) as NSNumber) ?? "2025"
    }

    var body: some View {
        Text("© \(currentYear) Denis Steinhorst\nAll Rights Reserved")
            .font(.system(size: 14))
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)
            .padding(.top, 8)
    }
}
