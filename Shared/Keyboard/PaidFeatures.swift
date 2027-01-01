import Foundation

/// The features that have to be bought. Which product unlocks which of them is in PurchaseStore.products
enum PaidFeature: String, CaseIterable {
    /// The sets of themes that come with the app (KeyboardTheme.sets)
    case springThemes, winterThemes
    /// The user's own themes, made of colors and a photo
    case customThemes
    /// The unusual fonts for the keys, each on its own (KeyFont.display)
    case dotFont, delaFont, markerFont, hachimaruFont, reggaeFont, stickFont, zeroFont
}

/// Which paid features are unlocked. The app writes it from the App Store's record (PurchaseStore) and the keyboard
/// reads it here: an extension may not offer purchases itself (App Review Guidelines 4.4), and reading the App Group
/// works without Full Access.
/// It is not under "keyboard.", so exporting the settings or copying them to Kanaria Dev does not carry it along
enum PaidFeatures {
    private static let storage = KanariaStorage(prefix: "purchase")
    private static let unlockedKey = "unlocked"

    static var unlocked: Set<PaidFeature> {
        get { Set((storage.defaults.stringArray(forKey: storage.key(unlockedKey)) ?? []).compactMap(PaidFeature.init(rawValue:))) }
        set { storage.defaults.set(newValue.map(\.rawValue).sorted(), forKey: storage.key(unlockedKey)) }
    }

    static func isUnlocked(_ feature: PaidFeature) -> Bool { unlocked.contains(feature) }
}
