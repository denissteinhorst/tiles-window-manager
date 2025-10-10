import SwiftUI

struct SettingsLanguageSection: View {
    @ObservedObject private var globalStore: GlobalStore = .shared
    @State private var selectedLanguage: Language = .english

    init() {
        // Initialize with stored language if any
        _selectedLanguage = State(initialValue: GlobalStore.shared.global.language ?? .english)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("🟢Internationalization")
                .font(.system(size: 13, weight: .semibold))

            GroupBox {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("🟢Language")
                            .font(Theme.Typography.sectionTitle)
                        Spacer()
                        selectBox(
                            title: "🟢Language",
                            items: Language.allCases,
                            selectedItem: selectedLanguage
                        ) { language in
                            selectedLanguage = language
                            globalStore.updateLanguage(language)
                        }
                    }

                    Text("🟢Here you can choose your preferred language language")
                        .font(Theme.Typography.sectionBody)
                        .foregroundColor(.gray)
                        .frame(maxWidth: 500, alignment: .leading)
                        .padding(.top, -2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .onChange(of: globalStore.global.language) { _, newValue in
            if let newValue, newValue != selectedLanguage {
                selectedLanguage = newValue
            }
        }
    }
}
