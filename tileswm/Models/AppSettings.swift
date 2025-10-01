import Foundation

struct AppSettings: Equatable {
    var accentColorPreference: AccentColorPreference
    var debounceDelay: Double
    var isAdvancedDebugEnabled: Bool
    var isBasicDebugEnabled: Bool
    var displayLanguage: Language
    var overlayOpacity: Double
    var profileManagerShortcut: ProfileManagerShortcut?
    var tileOverlayOpacity: Double
    var utilityKey: UtilityKey

    init(
        accentColorPreference: AccentColorPreference = DefaultConfiguration.accentColorPreference,
        debounceDelay: Double = DefaultConfiguration.debounceDelay,
        isAdvancedDebugEnabled: Bool = DefaultConfiguration.debugMode,
        isBasicDebugEnabled: Bool = DefaultConfiguration.basicDebugMode,
        displayLanguage: Language = DefaultConfiguration.language,
        overlayOpacity: Double = DefaultConfiguration.overlayOpacity,
        profileManagerShortcut: ProfileManagerShortcut? = DefaultConfiguration.profileManagerShortcut,
        tileOverlayOpacity: Double = DefaultConfiguration.tileOverlayOpacity,
        utilityKey: UtilityKey = DefaultConfiguration.utilityKey
    ) {
        self.accentColorPreference = accentColorPreference
        self.debounceDelay = debounceDelay
        self.isAdvancedDebugEnabled = isAdvancedDebugEnabled
        self.isBasicDebugEnabled = isBasicDebugEnabled
        self.displayLanguage = displayLanguage
        self.overlayOpacity = overlayOpacity
        self.profileManagerShortcut = profileManagerShortcut
        self.tileOverlayOpacity = tileOverlayOpacity
        self.utilityKey = utilityKey
    }

    static func defaults() -> AppSettings { AppSettings() }
}
