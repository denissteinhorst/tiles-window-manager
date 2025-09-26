// Deprecated wrapper retained temporarily for migration. Use SettingsProfileManagerShortcutSection instead.
import SwiftUI
import AppKit

@available(*, deprecated, message: "Use SettingsProfileManagerShortcutSection")
struct SettingsProfileEditorShortcutSection: View {
    private let globalStore: GlobalStore
    init(globalStore: GlobalStore) { self.globalStore = globalStore }
    var body: some View { SettingsProfileManagerShortcutSection(globalStore: globalStore) }
}
