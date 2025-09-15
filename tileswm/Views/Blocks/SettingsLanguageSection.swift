import SwiftUI

struct SettingsLanguageSection: View {
    @State private var selectedLanguage: Language = .english

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading) {
                HStack {
                    Text("🟢Language")
                        .font(.headline)
                    Spacer()
                    selectBox(
                        title: "🟢Language",
                        items: Language.allCases,
                        selectedItem: selectedLanguage
                    ) { language in
                        selectedLanguage = language
                        DebugStore.shared.addMessage(
                            source: "SettingsLanguageSection",
                            message: "Language changed to: \(language.displayName)",
                            group: "Informal"
                        )
                    }
                }
                Text("Here you can choose your preferred language language")
                    .font(.footnote)
                    .foregroundColor(.gray)
                    .frame(maxWidth: 500, alignment: .leading)
            }
        }
        .padding(16)
        .hairlineBorder()
        .padding(.horizontal, 16)
    }
}
