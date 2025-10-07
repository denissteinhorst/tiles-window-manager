import SwiftUI

// Plain JSON viewer without any syntax colorisation for fast rendering
struct JSONSyntaxHighlightedText: View {
    let jsonString: String

    var body: some View {
        Text(jsonString)
            .font(.system(size: 11, design: .monospaced))
            .foregroundColor(.primary)
    }
}
