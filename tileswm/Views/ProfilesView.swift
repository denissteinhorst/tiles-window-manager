import SwiftUI

// Placeholder view for forthcoming Profiles tab content.
// Currently empty per request – to be populated with profile management UI later.
struct ProfilesView: View {
    var body: some View {
        VStack(spacing: 16) {
            Text("🟢Profiles")
                .font(.title2)
                .padding(.top, 24)
            Text("This section will host advanced profile-related settings and tools in a future update.")
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    ProfilesView()
}
