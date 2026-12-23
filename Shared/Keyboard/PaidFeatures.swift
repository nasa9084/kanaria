import Foundation

/// The features that have to be bought. Which product unlocks which of them is in PurchaseStore.products
enum PaidFeature: String, CaseIterable {
    /// The basic themes, and the user's own made of colors and a photo (KeyboardTheme).
    /// Not every theme: one sold on its own gets a case of its own (KeyboardTheme.feature)
    case basicThemes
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
