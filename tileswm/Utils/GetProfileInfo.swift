import Foundation

func getProfileInfo(_ profile: Profile?) -> String {
    if let profileData = try? JSONEncoder().encode(profile),
       let profileString = String(data: profileData, encoding: .utf8) {
        return profileString
    }
    return "No profile loaded"
}
