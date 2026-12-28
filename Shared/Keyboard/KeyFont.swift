import Foundation

/// A font for the characters on the keys (and, if wanted, the candidates). Icons and emoji stay the system's.
/// Drawing with it is in KeyFont+UIKit.swift
struct KeyFont: Hashable, Identifiable {
    /// Saved in the settings: do not change
    let id: String
    let title: String
    /// nil: the system font
    var postScriptName: String?
    /// The heavier font of the family, where there is one
    var boldPostScriptName: String?
    /// The fonts are in the app, not in the keyboard, under their PostScript names. False for the ones that come with iOS
    var isBundled = false
    /// How much larger to draw it than the other fonts, for one whose characters are small for its size
    var scale = 1.0
    /// What has to be bought to use it on the keyboard (nil: free)
    var feature: PaidFeature?

    static let standard = KeyFont(id: "standard", title: "標準")

    static let free = [
        standard,
        KeyFont(id: "lineSeed", title: "LINE Seed", postScriptName: "LINESeedJP-Regular", boldPostScriptName: "LINESeedJP-Bold", isBundled: true),
        KeyFont(id: "mincho", title: "明朝", postScriptName: "HiraMinProN-W3", boldPostScriptName: "HiraMinProN-W6"),
        KeyFont(id: "yujiBoku", title: "手書き", postScriptName: "YujiBoku-Regular", isBundled: true, scale: 1.15),
    ]

    /// Each sold on its own
    static let display = [
        KeyFont(id: "dot", title: "ドット", postScriptName: "DotGothic16-Regular", isBundled: true, feature: .dotFont),
        KeyFont(id: "dela", title: "極太", postScriptName: "DelaGothicOne-Regular", isBundled: true, feature: .delaFont),
        KeyFont(id: "marker", title: "油性マジック", postScriptName: "YuseiMagic-Regular", isBundled: true, feature: .markerFont),
        KeyFont(id: "hachimaru", title: "はちまるポップ", postScriptName: "HachiMaruPop-Regular", isBundled: true, feature: .hachimaruFont),
        KeyFont(id: "reggae", title: "レゲエ", postScriptName: "ReggaeOne-Regular", isBundled: true, feature: .reggaeFont),
        KeyFont(id: "stick", title: "ステッキ", postScriptName: "Stick-Regular", isBundled: true, feature: .stickFont),
    ]

    static let all = free + display

    init(
        id: String, title: String, postScriptName: String? = nil, boldPostScriptName: String? = nil,
        isBundled: Bool = false, scale: Double = 1, feature: PaidFeature? = nil
    ) {
        self.id = id
        self.title = title
        self.postScriptName = postScriptName
        self.boldPostScriptName = boldPostScriptName
        self.isBundled = isBundled
        self.scale = scale
        self.feature = feature
    }

    init?(id: String) {
        guard let font = Self.all.first(where: { $0.id == id }) else { return nil }
        self = font
    }
}

extension KeyboardSettings {
    private static let keyFontStorage = KanariaStorage(prefix: "keyboard")
    private static let keyFontKey = "keyFont"
    private static let keyFontOnCandidatesKey = "keyFontOnCandidates"

    /// The chosen font. It can be one that is not bought (settings from another device). One this app does not have reads as standard
    static var chosenKeyFont: KeyFont {
        get { keyFontStorage.string(keyFontKey).flatMap(KeyFont.init(id:)) ?? .standard }
        set { keyFontStorage.set(newValue == .standard ? nil : newValue.id, keyFontKey) }
    }

    /// The font the keyboard uses: the chosen one, if it is free or bought
    static var activeKeyFont: KeyFont {
        let font = chosenKeyFont
        return font.feature.map(PaidFeatures.isUnlocked) ?? true ? font : .standard
    }

    static var activeCandidateFont: KeyFont { keyFontOnCandidates ? activeKeyFont : .standard }

    /// Whether the candidates (and the snippets) are in the font of the keys too
    static var keyFontOnCandidates: Bool {
        get { keyFontStorage.defaults.object(forKey: keyFontStorage.key(keyFontOnCandidatesKey)) as? Bool ?? true }
        set { keyFontStorage.defaults.set(newValue, forKey: keyFontStorage.key(keyFontOnCandidatesKey)) }
    }
}
