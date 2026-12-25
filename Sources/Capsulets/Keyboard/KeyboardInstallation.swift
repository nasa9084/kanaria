import Foundation

/// Whether the Kanaria keyboard is in the user's keyboard list
enum KeyboardInstallation {
    /// The keyboard extension's bundle ID, derived from the app's
    static var extensionBundleID: String {
        (Bundle.main.bundleIdentifier ?? "tech.web-apps.kanaria") + ".keyboard"
    }

    /// iOS lists the added keyboards' identifiers under this key in the app's defaults
    static var isAdded: Bool {
        isAdded(keyboards: UserDefaults.standard.array(forKey: "AppleKeyboards") as? [String], extensionID: extensionBundleID)
    }

    /// nil when the list cannot be read: treat it as added so the prompt does not nag
    static func isAdded(keyboards: [String]?, extensionID: String) -> Bool {
        guard let keyboards else { return true }
        return keyboards.contains(extensionID)
    }
}
