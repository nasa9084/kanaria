import Foundation

enum AppName {
    /// The name on the Home Screen and in Settings: "Kanaria", or "Kanaria Dev" in the development build
    static let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Kanaria"
}
