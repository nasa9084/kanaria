import Foundation

/// Whether the paid features are unlocked. The app writes it from the App Store's record (PurchaseStore) and the keyboard
/// reads it here: an extension may not offer purchases itself (App Review Guidelines 4.4), and reading the App Group
/// works without Full Access.
/// It is not under "keyboard.", so exporting the settings or copying them to Kanaria Dev does not carry it along
enum PaidFeatures {
    private static let storage = KanariaStorage(prefix: "purchase")
    private static let unlockedKey = "unlocked"

    static var isUnlocked: Bool {
        get { storage.defaults.bool(forKey: storage.key(unlockedKey)) }
        set { storage.defaults.set(newValue, forKey: storage.key(unlockedKey)) }
    }
}
