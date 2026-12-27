import Conversion
import Foundation
import Foundation

/// Keyboard settings (changed in the app and read by the keyboard extension; App Group UserDefaults)
enum KeyboardSettings {
    private static let storage = KanariaStorage(prefix: "keyboard")
    /// Where the delete key's line-delete distance was kept before it became a per-key flick setting (read once to move it)
    private static let legacyDeleteFlickDistanceKey = "deleteFlickDistance"
    static let defaultDeleteFlickDistance = FlickSensitivity.deleteDefaultDistance

    // MARK: - Colors

    private static let accentColorKey = "accentColor"

    /// The choices of colors used for flick display, candidate selection, and the confirm key. Values are hex RGB
    static let accentColorChoices: [(title: String, hex: String)] = [
        ("青", "3478F6"),
        ("水色", "32ADE6"),
        ("緑", "34C759"),
        ("オレンジ", "FF9500"),
        ("赤", "FF3B30"),
        ("ピンク", "FF2D55"),
        ("紫", "AF52DE"),
        ("グレー", "8E8E93"),
    ]
    static let defaultAccentColor = "3478F6"

    // MARK: - Position and width on wide screens

    /// The flick keyboard's position (the key name is from before QWERTY had its own setting)
    private static let wideAlignmentKey = "wideAlignment"
    private static let qwertyWideAlignmentKey = "qwertyWideAlignment"

    /// Where to place the keyboard when the screen is wide, such as the inner screen of the iPhone Duo
    enum WideAlignment: String, CaseIterable {
        case leading, center, trailing
        /// Not narrowed: use the whole width (for typing QWERTY with both hands)
        case stretch
        /// Keys at both the left and right edges, for typing with either thumb (each side has all the flick keys; QWERTY is split)
        case both

        /// Whether the keyboard is narrowed and moved to one place
        var isNarrowed: Bool {
            switch self {
            case .leading, .center, .trailing: true
            case .stretch, .both: false
            }
        }

        var title: String {
            switch self {
            case .leading: "左"
            case .center: "中央"
            case .trailing: "右"
            case .stretch: "全幅"
            case .both: "両側"
            }
        }
    }

    /// The flick keyboard's position on wide screens
    static var wideAlignment: WideAlignment {
        get { storage.string(wideAlignmentKey).flatMap(WideAlignment.init(rawValue:)) ?? .center }
        set { storage.set(newValue.rawValue, wideAlignmentKey) }
    }

    /// The QWERTY keyboard's position, if chosen. Until then it follows the flick keyboard's
    static var qwertyWideAlignmentIfSet: WideAlignment? {
        get { storage.string(qwertyWideAlignmentKey).flatMap(WideAlignment.init(rawValue:)) }
        set { storage.set(newValue?.rawValue, qwertyWideAlignmentKey) }
    }

    /// The QWERTY keyboard's position on wide screens
    static var qwertyWideAlignment: WideAlignment {
        get { qwertyWideAlignmentIfSet ?? wideAlignment }
        set { qwertyWideAlignmentIfSet = newValue }
    }

    private static let wideWidthKey = "wideWidth"
    private static let qwertyWideWidthKey = "qwertyWideWidth"
    private static let sideGapKey = "sideGap"
    private static let qwertySideGapKey = "qwertySideGap"

    /// The widths the keyboard can be narrowed to on wide screens (the inner screen of the iPhone Duo gives it about 790pt)
    static let wideWidthRange: ClosedRange<Double> = 340...700
    static let wideWidthStep: Double = 10
    /// About as wide as a larger iPhone
    static let defaultWideWidth: Double = 440

    /// The empty space between the two sides when the keys are on both sides
    static let sideGapRange: ClosedRange<Double> = 30...300
    static let sideGapStep: Double = 10
    /// Leaves each side 320pt on the inner screen of the iPhone Duo, about the reach of a thumb from the edge
    static let defaultSideGap: Double = 150

    /// A stored or imported width for wide screens, if it is within the range
    static func wideWidth(from value: Double?) -> Double? {
        value.flatMap { wideWidthRange.contains($0) ? $0 : nil }
    }

    /// The flick keyboard's width on wide screens when narrowed
    static var wideWidth: Double {
        get { wideWidth(from: storage.defaults.double(forKey: storage.key(wideWidthKey))) ?? defaultWideWidth }
        set { storage.defaults.set(newValue, forKey: storage.key(wideWidthKey)) }
    }

    /// The QWERTY keyboard's width there, if chosen. Until then it follows the flick keyboard's
    static var qwertyWideWidthIfSet: Double? {
        get { wideWidth(from: storage.defaults.double(forKey: storage.key(qwertyWideWidthKey))) }
        set { storage.defaults.set(newValue, forKey: storage.key(qwertyWideWidthKey)) }
    }

    /// The QWERTY keyboard's width on wide screens when narrowed
    static var qwertyWideWidth: Double {
        get { qwertyWideWidthIfSet ?? wideWidth }
        set { qwertyWideWidthIfSet = newValue }
    }

    /// A stored or imported space between the two sides, if it is within the range
    static func sideGap(from value: Double?) -> Double? {
        value.flatMap { sideGapRange.contains($0) ? $0 : nil }
    }

    /// The space between the two sides of the flick keyboard
    static var sideGap: Double {
        get { sideGap(from: storage.defaults.double(forKey: storage.key(sideGapKey))) ?? defaultSideGap }
        set { storage.defaults.set(newValue, forKey: storage.key(sideGapKey)) }
    }

    /// The space between the two sides of the QWERTY keyboard, if chosen. Until then it follows the flick keyboard's
    static var qwertySideGapIfSet: Double? {
        get { sideGap(from: storage.defaults.double(forKey: storage.key(qwertySideGapKey))) }
        set { storage.defaults.set(newValue, forKey: storage.key(qwertySideGapKey)) }
    }

    /// The space between the two sides of the QWERTY keyboard
    static var qwertySideGap: Double {
        get { qwertySideGapIfSet ?? sideGap }
        set { qwertySideGapIfSet = newValue }
    }

    // MARK: - Position and width on the outer screen of the iPhone Duo

    private static let outerAlignmentKey = "outerAlignment"
    private static let qwertyOuterAlignmentKey = "qwertyOuterAlignment"
    private static let outerWidthKey = "outerWidth"
    private static let qwertyOuterWidthKey = "qwertyOuterWidth"

    /// The positions offered on the outer screen. "Both sides" is not among them: each side would be only about 220pt wide
    static let outerAlignmentChoices: [WideAlignment] = [.stretch, .leading, .center, .trailing]
    /// The widths the keyboard can be narrowed to (440: as wide as the largest iPhone other than the Duo)
    static let outerWidthRange: ClosedRange<Double> = 340...440
    static let outerWidthStep: Double = 10
    /// About as wide as an iPhone 18 Pro (402pt)
    static let defaultOuterWidth: Double = 400

    /// A stored or imported position, if it is one offered on the outer screen
    static func outerAlignment(from value: String?) -> WideAlignment? {
        value.flatMap(WideAlignment.init(rawValue:)).flatMap { outerAlignmentChoices.contains($0) ? $0 : nil }
    }

    /// The flick keyboard's position on the outer screen
    static var outerAlignment: WideAlignment {
        get { outerAlignment(from: storage.string(outerAlignmentKey)) ?? .stretch }
        set { storage.set(newValue.rawValue, outerAlignmentKey) }
    }

    /// The QWERTY keyboard's position on the outer screen, if chosen. Until then it follows the flick keyboard's
    static var qwertyOuterAlignmentIfSet: WideAlignment? {
        get { outerAlignment(from: storage.string(qwertyOuterAlignmentKey)) }
        set { storage.set(newValue?.rawValue, qwertyOuterAlignmentKey) }
    }

    /// The QWERTY keyboard's position on the outer screen
    static var qwertyOuterAlignment: WideAlignment {
        get { qwertyOuterAlignmentIfSet ?? outerAlignment }
        set { qwertyOuterAlignmentIfSet = newValue }
    }

    /// A stored or imported width, if it is within the range
    static func outerWidth(from value: Double?) -> Double? {
        value.flatMap { outerWidthRange.contains($0) ? $0 : nil }
    }

    /// The flick keyboard's width on the outer screen when narrowed
    static var outerWidth: Double {
        get { outerWidth(from: storage.defaults.double(forKey: storage.key(outerWidthKey))) ?? defaultOuterWidth }
        set { storage.defaults.set(newValue, forKey: storage.key(outerWidthKey)) }
    }

    /// The QWERTY keyboard's width there, if chosen. Until then it follows the flick keyboard's
    static var qwertyOuterWidthIfSet: Double? {
        get { outerWidth(from: storage.defaults.double(forKey: storage.key(qwertyOuterWidthKey))) }
        set { storage.defaults.set(newValue, forKey: storage.key(qwertyOuterWidthKey)) }
    }

    /// The QWERTY keyboard's width on the outer screen when narrowed
    static var qwertyOuterWidth: Double {
        get { qwertyOuterWidthIfSet ?? outerWidth }
        set { qwertyOuterWidthIfSet = newValue }
    }

    static var accentColor: String {
        get { storage.string(accentColorKey) ?? defaultAccentColor }
        set { storage.set(newValue, accentColorKey) }
    }

    // MARK: - Height

    private static let keyHeightPercentKey = "keyHeightPercent"

    /// The height of the keys, in percent of the standard one. The candidates above them stay as they are
    static let keyHeightPercentRange: ClosedRange<Double> = 90...120
    static let keyHeightPercentStep: Double = 5
    static let defaultKeyHeightPercent: Double = 100

    /// A stored or imported height, if it is within the range
    static func keyHeightPercent(from value: Double?) -> Double? {
        value.flatMap { keyHeightPercentRange.contains($0) ? $0 : nil }
    }

    static var keyHeightPercent: Double {
        get { keyHeightPercent(from: storage.defaults.double(forKey: storage.key(keyHeightPercentKey))) ?? defaultKeyHeightPercent }
        set { storage.defaults.set(newValue, forKey: storage.key(keyHeightPercentKey)) }
    }

    // MARK: - Layouts

    private static let layoutsKey = "layouts"

    /// The layouts the globe key goes through
    enum Layouts: String, CaseIterable, Identifiable {
        case both, flick, qwerty

        var id: String { rawValue }

        var title: String {
            switch self {
            case .both: "フリックとQWERTY"
            case .flick: "フリックだけ"
            case .qwerty: "QWERTYだけ"
            }
        }
    }

    static var layouts: Layouts {
        get { storage.string(layoutsKey).flatMap(Layouts.init(rawValue:)) ?? .both }
        set { storage.set(newValue.rawValue, layoutsKey) }
    }

    // MARK: - Learning

    private static let learningModeKey = "learningMode"
    private static let pausedLearningModeKey = "pausedLearningMode"

    /// What becomes of the candidates chosen. Each stops more than the one before it
    enum LearningMode: String, CaseIterable, Identifiable {
        case learn
        /// What was learned so far is still used
        case keep
        /// What was learned so far stays stored, but the candidates are as if nothing had been learned
        case ignore

        var id: String { rawValue }

        var title: String {
            switch self {
            case .learn: "学習する"
            case .keep: "新しく覚えない"
            case .ignore: "学習を反映しない"
            }
        }

        /// The one of the two that stops more
        func stricter(_ other: LearningMode) -> LearningMode {
            self == .ignore || other == .ignore ? .ignore : (self == .keep || other == .keep ? .keep : .learn)
        }
    }

    static var learningMode: LearningMode {
        get { storage.string(learningModeKey).flatMap(LearningMode.init(rawValue:)) ?? .learn }
        set { storage.set(newValue.rawValue, learningModeKey) }
    }

    /// The modes the key that stops learning can go to (FunctionKeyLayout.Key.learning)
    static let pausedLearningModeChoices: [LearningMode] = [.keep, .ignore]

    /// A stored or imported mode, if that key can go to it
    static func pausedLearningMode(from value: String?) -> LearningMode? {
        value.flatMap(LearningMode.init(rawValue:)).flatMap { pausedLearningModeChoices.contains($0) ? $0 : nil }
    }

    static var pausedLearningMode: LearningMode {
        get { pausedLearningMode(from: storage.string(pausedLearningModeKey)) ?? .keep }
        set { storage.set(newValue.rawValue, pausedLearningModeKey) }
    }

    // MARK: - Key style

    private static let keyStyleKey = "keyStyle"

    /// How the keys look. The keyboard's height is the same in every style.
    /// A value no longer offered (such as the old "tile") reads as standard
    enum KeyStyle: String, CaseIterable, Identifiable {
        /// Rounded keys floating a little on a soft shadow
        case standard
        /// No shadow, with function keys close to the background
        case flat
        /// Keys drawn by a thin line, with function keys unfilled
        case outline

        var id: String { rawValue }

        var title: String {
            switch self {
            case .standard: "標準"
            case .flat: "フラット"
            case .outline: "輪郭線"
            }
        }
    }

    static var keyStyle: KeyStyle {
        get { storage.string(keyStyleKey).flatMap(KeyStyle.init(rawValue:)) ?? .standard }
        set { storage.set(newValue.rawValue, keyStyleKey) }
    }

    private static let zenzaiEnabledKey = "zenzaiEnabled"

    /// Use Zenzai (neural kana-kanji conversion; experimental, off unless turned on)
    static var zenzaiEnabled: Bool {
        get { storage.defaults.bool(forKey: storage.key(zenzaiEnabledKey)) }
        set { storage.defaults.set(newValue, forKey: storage.key(zenzaiEnabledKey)) }
    }

    private static let zenzaiModelKey = "zenzaiModel"

    /// The model Zenzai uses. One this app does not have can be stored (settings from another version): the small one then
    static var zenzaiModel: ZenzaiModel {
        get { storage.string(zenzaiModelKey).flatMap(ZenzaiModel.init) ?? .small }
        set { storage.defaults.set(newValue.rawValue, forKey: storage.key(zenzaiModelKey)) }
    }

    private static let conversionEngineKey = "conversionEngine"

    /// Which engine converts. Takes effect the next time the keyboard appears.
    /// Unless one was chosen, it is what the keyboard decided on (DefaultEngine).
    /// An engine this app does not have can be stored (settings from a newer version): azooKey then
    static var conversionEngine: EngineID {
        get {
            let id = storage.string(conversionEngineKey) ?? UserDefaults.standard.string(forKey: DefaultEngine.decidedKey) ?? ""
            return ConversionEngines.descriptor(EngineID(rawValue: id)).id
        }
        set { storage.defaults.set(newValue.rawValue, forKey: storage.key(conversionEngineKey)) }
    }

    static var hasChosenEngine: Bool { storage.string(conversionEngineKey) != nil }

    /// Whether anything of the keyboard is stored: a setting, a snippet, a registered word
    static var hasAny: Bool {
        storage.defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix(storage.key("")) }
    }

    /// The settings only this engine has
    static func engineSettings(for engine: EngineDescriptor) -> EngineSettings {
        var settings = EngineSettings()
        for option in engine.options {
            settings[option] = storage.defaults.bool(forKey: storage.key(option.id))
        }
        return settings
    }

    static func setEngineOption(_ option: EngineOption, _ isOn: Bool) {
        storage.defaults.set(isOn, forKey: storage.key(option.id))
    }

    private static let halfWidthKatakanaKey = "halfWidthKatakana"

    /// Offer half-width katakana among the conversion candidates, after the full-width katakana (on unless turned off)
    static var halfWidthKatakana: Bool {
        get { storage.defaults.object(forKey: storage.key(halfWidthKatakanaKey)) as? Bool ?? true }
        set { storage.defaults.set(newValue, forKey: storage.key(halfWidthKatakanaKey)) }
    }

    private static let leavesOneTimeCodeFieldsKey = "leavesOneTimeCodeFields"

    /// Move to the next keyboard in fields for one-time codes, where iOS's own keyboard offers the code (off unless turned on)
    static var leavesOneTimeCodeFields: Bool {
        get { storage.defaults.bool(forKey: storage.key(leavesOneTimeCodeFieldsKey)) }
        set { storage.defaults.set(newValue, forKey: storage.key(leavesOneTimeCodeFieldsKey)) }
    }

    private static let qwertyNumberRowKey = "qwertyNumberRow"

    /// Show a row of digits (1–0) above the QWERTY letters. The keyboard grows by one row (off unless turned on)
    static var qwertyNumberRow: Bool {
        get { storage.defaults.bool(forKey: storage.key(qwertyNumberRowKey)) }
        set { storage.defaults.set(newValue, forKey: storage.key(qwertyNumberRowKey)) }
    }

    private static let qwertyNumberRowWideOnlyKey = "qwertyNumberRowWideOnly"

    /// Show that row only on wide screens (off unless turned on)
    static var qwertyNumberRowWideOnly: Bool {
        get { storage.defaults.bool(forKey: storage.key(qwertyNumberRowWideOnlyKey)) }
        set { storage.defaults.set(newValue, forKey: storage.key(qwertyNumberRowWideOnlyKey)) }
    }

    private static let qwertyFlickDigitsKey = "qwertyFlickDigits"

    /// Flick down on the QWERTY top letter row to enter digits (off unless turned on)
    static var qwertyFlickDigits: Bool {
        get { storage.defaults.bool(forKey: storage.key(qwertyFlickDigitsKey)) }
        set { storage.defaults.set(newValue, forKey: storage.key(qwertyFlickDigitsKey)) }
    }

    private static let qwertyFlickUppercaseKey = "qwertyFlickUppercase"

    /// Flick up on a QWERTY letter key to enter its uppercase letter (off unless turned on, like the digits)
    static var qwertyFlickUppercase: Bool {
        get { storage.defaults.bool(forKey: storage.key(qwertyFlickUppercaseKey)) }
        set { storage.defaults.set(newValue, forKey: storage.key(qwertyFlickUppercaseKey)) }
    }

    private static let symbolLayoutKey = "symbolLayout"

    /// The symbols on the keys of the QWERTY numbers/symbols pages (only the changed keys are stored)
    static var symbolLayout: SymbolLayout {
        get { SymbolLayout(changes: storage.decode([String: [String]].self, symbolLayoutKey) ?? [:]) }
        set {
            if newValue.changes.isEmpty {
                storage.defaults.removeObject(forKey: storage.key(symbolLayoutKey))
            } else {
                storage.encode(newValue.changes, symbolLayoutKey)
            }
        }
    }

    private static let flickSymbolsKey = "flickSymbols"

    /// The symbols on the flicks of the kana and QWERTY letter keys (only the changed places are stored)
    static var flickSymbols: FlickSymbols {
        get { FlickSymbols(changes: storage.decode([String: String].self, flickSymbolsKey) ?? [:]) }
        set {
            if newValue.changes.isEmpty {
                storage.defaults.removeObject(forKey: storage.key(flickSymbolsKey))
            } else {
                storage.encode(newValue.changes, flickSymbolsKey)
            }
        }
    }

    private static let flickSymbolHintsKey = "flickSymbolHints"

    /// Show the symbols entered by flicking small on the kana and QWERTY letter keys (off unless turned on)
    static var flickSymbolHints: Bool {
        get { storage.defaults.bool(forKey: storage.key(flickSymbolHintsKey)) }
        set { storage.defaults.set(newValue, forKey: storage.key(flickSymbolHintsKey)) }
    }

    private static let functionKeyLayoutKey = "functionKeyLayout"

    /// Where the function keys are (only the keyboards with moved keys are stored)
    static var functionKeyLayout: FunctionKeyLayout {
        get { FunctionKeyLayout(changes: storage.decode([String: [String]].self, functionKeyLayoutKey) ?? [:]) }
        set {
            if newValue.changes.isEmpty {
                storage.defaults.removeObject(forKey: storage.key(functionKeyLayoutKey))
            } else {
                storage.encode(newValue.changes, functionKeyLayoutKey)
            }
        }
    }

    // MARK: - Flick sensitivity (character keys)

    private static let flickDistanceKey = "flickDistance"
    private static let flickDistanceOverridesKey = "flickDistanceOverrides"

    /// The distance (pt) beyond which moving the finger on a character key counts as a flick, for keys without their own setting
    static var flickDistance: Double {
        get {
            let value = storage.defaults.double(forKey: storage.key(flickDistanceKey))
            return FlickSensitivity.isValid(value) ? value : FlickSensitivity.defaultDistance
        }
        set {
            storage.defaults.set(FlickSensitivity.clamped(newValue), forKey: storage.key(flickDistanceKey))
        }
    }

    private static let quickTapTimeKey = "quickTapTime"

    /// The time (ms) within which letting go of a character key counts as a tap even if the finger moved a little past the
    /// flick distance (QuickTap). 0 is off
    static var quickTapTime: Double {
        get {
            let value = storage.defaults.double(forKey: storage.key(quickTapTimeKey))
            return QuickTap.isValid(value) ? value : QuickTap.defaultTime
        }
        set {
            storage.defaults.set(QuickTap.clamped(newValue), forKey: storage.key(quickTapTimeKey))
        }
    }

    /// Per-key distances, by key ID (FlickSensitivity.keyID). Keys not in it use flickDistance
    static var flickDistanceOverrides: [String: Double] {
        get {
            let stored = storage.defaults.dictionary(forKey: storage.key(flickDistanceOverridesKey)) ?? [:]
            var values = stored.compactMapValues { ($0 as? NSNumber)?.doubleValue }
                .filter { FlickSensitivity.isValid($0.value, for: $0.key) }
            if values[FlickSensitivity.deleteKeyID] == nil, let legacy = legacyDeleteFlickDistance {
                values[FlickSensitivity.deleteKeyID] = legacy
            }
            return values
        }
        set {
            let values = Dictionary(uniqueKeysWithValues: newValue
                .filter { FlickSensitivity.allKeyIDs.contains($0.key) }
                .map { ($0.key, FlickSensitivity.clamped($0.value, for: $0.key)) })
            // The getter has folded the old delete setting into newValue, so it can go now
            storage.defaults.removeObject(forKey: storage.key(legacyDeleteFlickDistanceKey))
            if values.isEmpty {
                storage.defaults.removeObject(forKey: storage.key(flickDistanceOverridesKey))
            } else {
                storage.defaults.set(values, forKey: storage.key(flickDistanceOverridesKey))
            }
        }
    }

    /// The distance for a key (its own setting, or the setting for all keys; the delete key has its own default instead)
    static func flickDistance(for keyID: String?) -> Double {
        if let keyID, let value = flickDistanceOverrides[keyID] {
            return value
        }
        return keyID == FlickSensitivity.deleteKeyID ? FlickSensitivity.deleteDefaultDistance : flickDistance
    }

    /// Before 1.1 the delete key's distance was a setting of its own (16/32/48/64). A changed value counts as the delete key's
    /// per-key setting until the per-key settings are next saved, which drops the old value.
    /// It is read, not moved, so the keyboard sees it even without Full Access (the App Group is read-only to it then)
    private static var legacyDeleteFlickDistance: Double? {
        let key = storage.key(legacyDeleteFlickDistanceKey)
        guard storage.defaults.object(forKey: key) != nil else { return nil }
        let value = storage.defaults.double(forKey: key)
        guard value != FlickSensitivity.deleteDefaultDistance,
              FlickSensitivity.isValid(value, for: FlickSensitivity.deleteKeyID)
        else { return nil }
        return value
    }

    /// The distance that counts as the delete key's line-delete flick (its per-key flick setting).
    /// Setting the default or a value outside the range removes the key's own setting
    static var deleteFlickDistance: Double {
        get { flickDistance(for: FlickSensitivity.deleteKeyID) }
        set {
            var values = flickDistanceOverrides
            let isOwn = newValue != FlickSensitivity.deleteDefaultDistance
                && FlickSensitivity.deleteRange.contains(newValue)
            values[FlickSensitivity.deleteKeyID] = isOwn ? newValue : nil
            flickDistanceOverrides = values
        }
    }
}
