import Foundation

/// Colors for the whole keyboard, and optionally a photo behind the keys. A paid feature (KeyboardTheme.feature).
/// The shape of the keys is a setting of its own (KeyboardSettings.KeyStyle) and works with every theme.
///
/// The user's own themes are saved in this form, so a value added later must be optional: those saved before do not have it.
/// What only a theme that comes with the app has (such as pictures for the keys) is looked up by its ID, not saved here:
/// a theme the user makes from it then has its colors only
struct KeyboardTheme: Codable, Hashable, Identifiable {
    /// Hex RGB ("3478F6")
    struct Colors: Codable, Hashable {
        var background: String
        var key: String
        var functionKey: String
        /// Flick display, candidate selection and the confirm key, in place of KeyboardSettings.accentColor
        var accent: String
        /// nil: black or white, whichever is easier to read on each color
        var text: String?

        /// The character on a surface of the given color
        func text(on surface: String) -> String { text ?? ThemeColor.readableText(on: surface) }

        fileprivate var isValid: Bool {
            [background, key, functionKey, accent, text ?? accent].allSatisfy { ThemeColor(hex: $0) != nil }
        }
    }

    var id: String
    var name: String
    var light: Colors
    /// In dark mode. nil: the same colors as in light mode
    var dark: Colors?
    /// Lay the background color behind the keys. false: only the keys are colored, and they lie on the gray iOS draws
    var hasBackground = true
    /// The file name of the photo (ThemePhotoStore)
    var photo: String?
    /// How much the background color is laid over the photo, so the candidates on it can be read
    var photoFade = 0.2
    /// Below 1, the photo shows through the keys
    var keyOpacity = 1.0

    static let photoFadeRange = 0.0...0.8
    static let keyOpacityRange = 0.3...1.0
    static let maxNameLength = 20
    static let maxCustomThemes = 30

    /// What has to be bought to use this theme on the keyboard
    var feature: PaidFeature {
        Self.sets.first { $0.themes.contains { $0.id == id } }?.feature ?? .customThemes
    }

    /// A photo is always on the background, whatever hasBackground is
    var drawsBackground: Bool { hasBackground || photo != nil }

    func colors(isDark: Bool) -> Colors { isDark ? dark ?? light : light }

    /// A theme from a file, if every value can be used. The photo is not in the file
    var sanitized: KeyboardTheme? {
        guard !id.isEmpty, light.isValid, dark?.isValid ?? true, photoFade.isFinite, keyOpacity.isFinite else { return nil }
        var theme = self
        theme.name = String(name.prefix(Self.maxNameLength))
        theme.photoFade = min(max(photoFade, Self.photoFadeRange.lowerBound), Self.photoFadeRange.upperBound)
        theme.keyOpacity = min(max(keyOpacity, Self.keyOpacityRange.lowerBound), Self.keyOpacityRange.upperBound)
        return theme
    }

    var withoutPhoto: KeyboardTheme {
        var theme = self
        theme.photo = nil
        return theme
    }

    // MARK: - The themes that come with the app

    /// Themes sold together. One sold on its own is a set of one
    struct ThemeSet: Identifiable {
        let feature: PaidFeature
        let name: String
        let themes: [KeyboardTheme]

        var id: PaidFeature { feature }
    }

    /// All of them have a background: with only the keys colored, a theme looks like nothing more than another accent color
    static let sets: [ThemeSet] = [
        ThemeSet(feature: .springThemes, name: "春セット", themes: [
            preset("sakura", "桜", ("FBE6EC", "FFFFFF", "F4C9D5", "C94F78"), ("2E1C23", "553541", "41272F", "EE8FAE")),
            preset("grass", "若草", ("E4EBD8", "FBFCF7", "C8D5B3", "5B7A36"), ("1C2416", "3B4A2F", "2A3621", "A3C776")),
            preset("sunny", "陽だまり", ("F3EADB", "FFFBF3", "E2D2B8", "9A6B2F"), ("28211A", "4C4033", "392F25", "DFAE6B")),
            preset("peach", "桃", ("FFE8E0", "FFFFFF", "FFC9B8", "D5532F"), ("301D18", "5A3930", "442A22", "FF9477")),
        ]),
        ThemeSet(feature: .winterThemes, name: "冬セット", themes: [
            preset("nightsky", "夜空", ("14213D", "2F416B", "1E2D50", "F2C94C"), nil),
            preset("ice", "氷", ("E3F2F7", "FFFFFF", "BADDEA", "2A7F9E"), ("13242C", "2C4753", "1D343E", "8AD4EC")),
            preset("snowlight", "雪明かり", ("ECEBF6", "FFFFFF", "CBC8E8", "625CA8"), ("20202E", "43435E", "2D2D42", "B4AFF0")),
            preset("fireplace", "暖炉", ("1E1B1A", "433D3A", "2E2927", "E8703A"), nil),
        ]),
    ]

    static let presets = sets.flatMap(\.themes)

    /// What a new theme starts from, unless it starts from another theme: about the standard colors
    static let starter = preset("starter", "", ("E5E5EA", "FFFFFF", "D2D6DD", "3478F6"), ("2B2B2D", "55585E", "37393E", "3478F6"), hasBackground: false)

    private typealias Values = (background: String, key: String, functionKey: String, accent: String)

    private static func preset(
        _ id: String, _ name: String, _ light: Values, _ dark: Values?, hasBackground: Bool = true
    ) -> KeyboardTheme {
        func colors(_ values: Values) -> Colors {
            Colors(background: values.background, key: values.key, functionKey: values.functionKey, accent: values.accent)
        }
        return KeyboardTheme(id: id, name: name, light: colors(light), dark: dark.map(colors), hasBackground: hasBackground)
    }
}

/// Calculations on a hex RGB color
struct ThemeColor: Equatable {
    var red: Double
    var green: Double
    var blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init?(hex: String) {
        guard hex.utf8.count == 6, hex.allSatisfy(\.isHexDigit), let value = UInt32(hex, radix: 16) else { return nil }
        red = Double((value >> 16) & 0xFF) / 255
        green = Double((value >> 8) & 0xFF) / 255
        blue = Double(value & 0xFF) / 255
    }

    var hex: String {
        [red, green, blue].map { String(format: "%02X", Int((min(max($0, 0), 1) * 255).rounded())) }.joined()
    }

    /// WCAG relative luminance
    var luminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// WCAG contrast ratio (1–21)
    func contrast(with other: ThemeColor) -> Double {
        let (high, low) = (max(luminance, other.luminance), min(luminance, other.luminance))
        return (high + 0.05) / (low + 0.05)
    }

    func mixed(with other: ThemeColor, _ amount: Double) -> ThemeColor {
        ThemeColor(
            red: red + (other.red - red) * amount, green: green + (other.green - green) * amount,
            blue: blue + (other.blue - blue) * amount
        )
    }

    // MARK: - On hex strings (a color that cannot be read counts as white)

    private static let white = ThemeColor(red: 1, green: 1, blue: 1)

    static func readableText(on surface: String) -> String {
        contrast("FFFFFF", surface) > contrast("000000", surface) ? "FFFFFF" : "000000"
    }

    /// On an accent color: white wherever it can be read (WCAG asks for 3:1 for large text), as on the standard keyboard.
    /// Black on a strong color looks dull even where its contrast is a little higher
    static func accentText(on accent: String) -> String {
        contrast("FFFFFF", accent) >= 3 ? "FFFFFF" : "000000"
    }

    static func contrast(_ a: String, _ b: String) -> Double {
        (ThemeColor(hex: a) ?? white).contrast(with: ThemeColor(hex: b) ?? white)
    }

    static func mix(_ a: String, _ b: String, _ amount: Double) -> String {
        (ThemeColor(hex: a) ?? white).mixed(with: ThemeColor(hex: b) ?? white, amount).hex
    }
}

extension KeyboardSettings {
    /// The chosen theme (nil: the standard colors). It can be chosen before buying, to see it in the app
    @KeyboardSetting(
        "themeID", standard: nil,
        load: { place in place.storage.string(place.name).map { .some($0) } },
        store: { $1.storage.set($0, $1.name) },
        toFile: { id in id.map { .string($0) } },
        fromFile: { value in value.string.map { .some($0) } },
        // Only a theme there is here
        merge: { _, id in (KeyboardTheme.presets + customThemes).contains { $0.id == id } ? .some(id) : nil },
        samples: { KeyboardTheme.presets.map(\.id) }
    )
    static var themeID: String?

    /// The themes made by the user
    @KeyboardSetting(
        "customThemes", standard: [],
        load: { $0.storage.decode([KeyboardTheme].self, $0.name) },
        store: { themes, place in
            if themes.isEmpty {
                place.defaults.removeObject(forKey: place.key)
            } else {
                place.storage.encode(themes, place.name)
            }
        },
        // A photo is never put in a file, nor taken from one
        toFile: { themes in themes.isEmpty ? nil : SettingValue(encoding: themes.map(\.withoutPhoto)) },
        // Keep only themes whose every value can be used
        fromFile: { value in
            value.decoded([KeyboardTheme].self)?.prefix(KeyboardTheme.maxCustomThemes).compactMap(\.sanitized?.withoutPhoto)
        },
        // The ones already here stay as they are (they may have a photo)
        merge: { current, new in
            var merged = current
            for theme in new where !(KeyboardTheme.presets + merged).contains(where: { $0.id == theme.id }) {
                merged.append(theme)
            }
            return Array(merged.prefix(KeyboardTheme.maxCustomThemes))
        }
    )
    static var customThemes: [KeyboardTheme]

    static var chosenTheme: KeyboardTheme? {
        guard let id = themeID else { return nil }
        return (KeyboardTheme.presets + customThemes).first { $0.id == id }
    }

    /// The theme the keyboard uses: the chosen one, once bought
    static var activeTheme: KeyboardTheme? {
        chosenTheme.flatMap { PaidFeatures.isUnlocked($0.feature) ? $0 : nil }
    }
}

/// The photos behind the keys, in the App Group (the app writes them, the keyboard only reads)
enum ThemePhotoStore {
    /// Set only by tests
    static var folderOverride: URL?

    static var folder: URL? {
        folderOverride ?? FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)?
            .appendingPathComponent("ThemePhotos", isDirectory: true)
    }

    static func url(_ name: String) -> URL? {
        // Only a plain file name: the value can come from a file made elsewhere
        guard !name.isEmpty, !name.contains("/"), !name.hasPrefix(".") else { return nil }
        return folder?.appendingPathComponent(name)
    }

    /// Saves the photo under a new name (so a keyboard still showing the old one is not affected)
    static func save(_ data: Data) throws -> String {
        guard let folder else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".jpg"
        // Readable while the device is locked: the keyboard is used on the lock screen too (replying to a notification)
        try data.write(
            to: folder.appendingPathComponent(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
        return name
    }

    /// Deletes the photos no theme uses any more
    static func removeUnused(by themes: [KeyboardTheme]) {
        guard let folder, let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        let used = Set(themes.compactMap(\.photo))
        for name in names where !used.contains(name) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }
}
