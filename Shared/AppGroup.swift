import Foundation

/// Storage shared by Kanaria and its keyboard extension (the App Group group.<app Bundle ID>)
enum AppGroup {
    static let baseBundleID = "tech.web-apps.kanaria"
    /// The suffix of the extension's Bundle ID (stripped to get back to the app's Bundle ID).
    /// An App ID registered with Apple must match exactly, including case, and the one registered is lowercase
    static let extensionBundleSuffixes = [".keyboard"]

    /// Build the App Group ID from the running Bundle ID, so the app, the extension and the test hosts
    /// (each with its own Bundle ID and App Group) all find their group.
    static var id: String {
        groupID(forBundleID: Bundle.main.bundleIdentifier ?? baseBundleID)
    }

    /// Build the App Group ID from a Bundle ID (for an extension's Bundle ID, strip the suffix to get the main app's).
    /// The suffix comparison is case-sensitive
    static func groupID(forBundleID bundleID: String) -> String {
        var id = bundleID
        for suffix in extensionBundleSuffixes where id.hasSuffix(suffix) {
            id.removeLast(suffix.count)
            break
        }
        return "group." + id
    }

    static var defaults: UserDefaults {
        UserDefaults(suiteName: id) ?? .standard
    }
}

/// Prefix keys per feature (for example "keyboard.") so names do not collide within the same UserDefaults
struct CapsuletStorage {
    let prefix: String

    var defaults: UserDefaults { AppGroup.defaults }

    func key(_ name: String) -> String { "\(prefix).\(name)" }

    func string(_ name: String) -> String? { defaults.string(forKey: key(name)) }
    func set(_ value: String?, _ name: String) { defaults.set(value, forKey: key(name)) }

    func decode<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        guard let data = defaults.data(forKey: key(name)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    func encode<T: Encodable>(_ value: T, _ name: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key(name))
        }
    }
}
