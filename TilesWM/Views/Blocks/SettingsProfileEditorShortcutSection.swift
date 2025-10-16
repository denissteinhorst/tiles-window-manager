// Deprecated wrapper retained temporarily for migration. Use SettingsProfileCyclingShortcutSection instead.
import SwiftUI
import AppKit

@available(*, deprecated, message: "Use SettingsProfileCyclingShortcutSection")
struct SettingsProfileEditorShortcutSection: View {
    private let globalStore: GlobalStore
    init(globalStore: GlobalStore) { self.globalStore = globalStore }
    var body: some View { SettingsProfileCyclingShortcutSection(globalStore: globalStore) }
}
