import Conversion
import Foundation

/// Keyboard settings (changed in the app and read by the keyboard extension; App Group UserDefaults).
/// To add one, declare it with @KeyboardSetting and put it in `all`
enum KeyboardSettings {
    private static let storage = KanariaStorage(prefix: "keyboard")
    static let defaultDeleteFlickDistance = FlickSensitivity.deleteDefaultDistance

    /// Every setting. The data file, the test host and the tests of all settings go through this list.
    /// The user's own themes come before the chosen theme, which may be one of them
    static var all: [any AnyKeyboardSetting] {
        let settings: [any AnyKeyboardSetting] = [
            $accentColor, $keyStyle, $chosenKeyFont, $keyFontOnCandidates, $customThemes, $themeID, $keyHeightPercent,
            $wideAlignment, $qwertyWideAlignmentIfSet, $wideWidth, $qwertyWideWidthIfSet, $sideGap, $qwertySideGapIfSet, $candidatesMatchKeyWidth,
            $outerAlignment, $qwertyOuterAlignmentIfSet, $outerWidth, $qwertyOuterWidthIfSet,
            $layouts, $qwertyNumberRow, $qwertyNumberRowWideOnly, $qwertyFlickDigits, $qwertyFlickUppercase,
            $symbolLayout, $flickSymbols, $flickSymbolHints, $functionKeyLayout,
            $flickDistance, $flickDistanceOverrides, $quickTapTime, $cursorHandlePlace, $cursorRowHeight, $cursorRowLook, $spaceSwipeMovesCursor, $cursorSwipeStep,
            $chosenEngine, $zenzaiEnabled, $zenzaiModel,
            $learningMode, $pausedLearningMode, $halfWidthKatakana, $leavesOneTimeCodeFields, $restoresSearchText,
        ]
        return settings + ConversionEngines.available.flatMap(\.options).map { engineOption($0) as any AnyKeyboardSetting }
    }

    // MARK: - Colors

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

    /// Any color can be stored, but only one of the choices is taken from a file
    @KeyboardSetting(
        "accentColor", standard: defaultAccentColor, isAlwaysInFile: true,
        load: { $0.storage.string($0.name) },
        store: { $1.storage.set($0, $1.name) },
        toFile: { .string($0) },
        fromFile: { value in value.string.flatMap { hex in accentColorChoices.contains { $0.hex == hex } ? hex : nil } },
        samples: { accentColorChoices.map(\.hex) }
    )
    static var accentColor: String

    // MARK: - Position and width on wide screens

    /// Where to place the keyboard when the screen is wide, such as the inner screen of the iPhone Duo
    enum WideAlignment: String, CaseIterable {
        case leading, center, trailing
        /// Not narrowed: use the whole width (for typing QWERTY with both hands)
        case stretch
        /// Keys at both the left and right edges, for typing with either thumb (each side has all the flick keys; QWERTY is split)
        case both
        /// The narrowed keys at one edge, and the candidates beside them on the rest of the screen, as a list instead of the strip above the keys.
        /// Named after the side of the candidates
        case candidatesRight, candidatesLeft

        /// Whether the candidates are beside the keys
        var hasCandidatesBeside: Bool { self == .candidatesRight || self == .candidatesLeft }

        /// Whether the width chosen for the keys has an effect
        var usesWidth: Bool { isNarrowed || hasCandidatesBeside }

        /// Whether the keyboard is narrowed and moved to one place
        var isNarrowed: Bool {
            switch self {
            case .leading, .center, .trailing: true
            case .stretch, .both, .candidatesRight, .candidatesLeft: false
            }
        }

        var title: String {
            switch self {
            case .leading: "左"
            case .center: "中央"
            case .trailing: "右"
            case .stretch: "全幅"
            case .both: "両側"
            case .candidatesRight: "候補を右に"
            case .candidatesLeft: "候補を左に"
            }
        }
    }

    /// The flick keyboard's position on wide screens (the key name is from before QWERTY had its own setting)
    @KeyboardSetting("wideAlignment", standard: .center, choices: WideAlignment.allCases, isAlwaysInFile: true)
    static var wideAlignment: WideAlignment

    /// The QWERTY keyboard's position, if chosen. Until then it follows the flick keyboard's
    @KeyboardSetting("qwertyWideAlignment", choices: WideAlignment.allCases)
    static var qwertyWideAlignmentIfSet: WideAlignment?

    /// The QWERTY keyboard's position on wide screens
    static var qwertyWideAlignment: WideAlignment {
        get { qwertyWideAlignmentIfSet ?? wideAlignment }
        set { qwertyWideAlignmentIfSet = newValue }
    }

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

    /// The flick keyboard's width on wide screens when narrowed
    @KeyboardSetting("wideWidth", standard: defaultWideWidth, range: wideWidthRange)
    static var wideWidth: Double

    /// The QWERTY keyboard's width there, if chosen. Until then it follows the flick keyboard's
    @KeyboardSetting("qwertyWideWidth", range: wideWidthRange)
    static var qwertyWideWidthIfSet: Double?

    /// The QWERTY keyboard's width on wide screens when narrowed
    static var qwertyWideWidth: Double {
        get { qwertyWideWidthIfSet ?? wideWidth }
        set { qwertyWideWidthIfSet = newValue }
    }

    /// The space between the two sides of the flick keyboard
    @KeyboardSetting("sideGap", standard: defaultSideGap, range: sideGapRange)
    static var sideGap: Double

    /// The space between the two sides of the QWERTY keyboard, if chosen. Until then it follows the flick keyboard's
    @KeyboardSetting("qwertySideGap", range: sideGapRange)
    static var qwertySideGapIfSet: Double?

    /// The space between the two sides of the QWERTY keyboard
    static var qwertySideGap: Double {
        get { qwertySideGapIfSet ?? sideGap }
        set { qwertySideGapIfSet = newValue }
    }

    /// With the candidates beside the keys, make them as wide as the keys instead of using the rest of the screen
    @KeyboardSetting("candidatesMatchKeyWidth")
    static var candidatesMatchKeyWidth: Bool

    /// The candidates beside the keys do not get narrower than this
    static let minCandidatesWidth: Double = 200

    /// The widths of the keys and of the candidates beside them, on a screen this wide.
    /// The keys give way: to leave minCandidatesWidth, or to half of the screen when both have the same width
    static func widthsBeside(in total: Double, keys: Double, matching: Bool) -> (keys: Double, candidates: Double) {
        let keys = min(keys, matching ? total / 2 : total - minCandidatesWidth)
        return (keys, matching ? keys : total - keys)
    }

    // MARK: - Position and width on the outer screen of the iPhone Duo

    /// The positions offered on the outer screen. "Both sides" is not among them: each side would be only about 220pt wide
    static let outerAlignmentChoices: [WideAlignment] = [.stretch, .leading, .center, .trailing]
    /// The widths the keyboard can be narrowed to (440: as wide as the largest iPhone other than the Duo)
    static let outerWidthRange: ClosedRange<Double> = 340...440
    static let outerWidthStep: Double = 10
    /// About as wide as an iPhone 18 Pro (402pt)
    static let defaultOuterWidth: Double = 400

    /// The flick keyboard's position on the outer screen
    @KeyboardSetting("outerAlignment", standard: .stretch, choices: outerAlignmentChoices)
    static var outerAlignment: WideAlignment

    /// The QWERTY keyboard's position on the outer screen, if chosen. Until then it follows the flick keyboard's
    @KeyboardSetting("qwertyOuterAlignment", choices: outerAlignmentChoices)
    static var qwertyOuterAlignmentIfSet: WideAlignment?

    /// The QWERTY keyboard's position on the outer screen
    static var qwertyOuterAlignment: WideAlignment {
        get { qwertyOuterAlignmentIfSet ?? outerAlignment }
        set { qwertyOuterAlignmentIfSet = newValue }
    }

    /// The flick keyboard's width on the outer screen when narrowed
    @KeyboardSetting("outerWidth", standard: defaultOuterWidth, range: outerWidthRange)
    static var outerWidth: Double

    /// The QWERTY keyboard's width there, if chosen. Until then it follows the flick keyboard's
    @KeyboardSetting("qwertyOuterWidth", range: outerWidthRange)
    static var qwertyOuterWidthIfSet: Double?

    /// The QWERTY keyboard's width on the outer screen when narrowed
    static var qwertyOuterWidth: Double {
        get { qwertyOuterWidthIfSet ?? outerWidth }
        set { qwertyOuterWidthIfSet = newValue }
    }

    // MARK: - Height

    /// The height of the keys, in percent of the standard one. The candidates above them stay as they are
    static let keyHeightPercentRange: ClosedRange<Double> = 90...120
    static let keyHeightPercentStep: Double = 5
    static let defaultKeyHeightPercent: Double = 100

    @KeyboardSetting("keyHeightPercent", standard: defaultKeyHeightPercent, range: keyHeightPercentRange)
    static var keyHeightPercent: Double

    // MARK: - Layouts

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

    @KeyboardSetting("layouts", standard: .both, choices: Layouts.allCases)
    static var layouts: Layouts

    // MARK: - Learning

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

    @KeyboardSetting("learningMode", standard: .learn, choices: LearningMode.allCases)
    static var learningMode: LearningMode

    /// The modes the key that stops learning can go to (FunctionKeyLayout.Key.learning)
    static let pausedLearningModeChoices: [LearningMode] = [.keep, .ignore]

    @KeyboardSetting("pausedLearningMode", standard: .keep, choices: pausedLearningModeChoices)
    static var pausedLearningMode: LearningMode

    // MARK: - Key style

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

    @KeyboardSetting("keyStyle", standard: .standard, choices: KeyStyle.allCases)
    static var keyStyle: KeyStyle

    // MARK: - Conversion

    /// Use Zenzai (neural kana-kanji conversion; experimental, off unless turned on)
    @KeyboardSetting("zenzaiEnabled")
    static var zenzaiEnabled: Bool

    /// The model Zenzai uses. One this app does not have can be stored (settings from another version): the small one then
    @KeyboardSetting("zenzaiModel", standard: .small, choices: ZenzaiModel.allCases)
    static var zenzaiModel: ZenzaiModel

    /// The engine chosen in the settings, or the one the app or the keyboard decided on (DefaultEngine) and stored as if chosen.
    /// One this app does not have can be stored (settings from a newer version), but is not taken from a file
    @KeyboardSetting(
        "conversionEngine", standard: nil,
        load: { place in place.storage.string(place.name).map { EngineID(rawValue: $0) } },
        store: { $1.storage.set($0?.rawValue, $1.name) },
        toFile: { id in id.map { .string($0.rawValue) } },
        fromFile: { value in
            ConversionEngines.available.map(\.id).first { $0.rawValue == value.string }.map { .some($0) }
        },
        samples: { ConversionEngines.available.map(\.id) }
    )
    static var chosenEngine: EngineID?

    /// Which engine converts. Takes effect the next time the keyboard appears.
    /// Unless one was chosen, it is what the keyboard decided on (DefaultEngine).
    /// azooKey for one this app does not have
    static var conversionEngine: EngineID {
        get {
            let id = chosenEngine ?? EngineID(rawValue: UserDefaults.standard.string(forKey: DefaultEngine.decidedKey) ?? "")
            return ConversionEngines.descriptor(id).id
        }
        set { chosenEngine = newValue }
    }

    static var hasChosenEngine: Bool { chosenEngine != nil }

    /// Whether anything of the keyboard is stored: a setting, a snippet, a registered word
    static var hasAny: Bool {
        storage.defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix(storage.key("")) }
    }

    /// The settings only this engine has
    static func engineSettings(for engine: EngineDescriptor) -> EngineSettings {
        var settings = EngineSettings()
        for option in engine.options {
            settings[option] = engineOption(option).wrappedValue
        }
        return settings
    }

    static func setEngineOption(_ option: EngineOption, _ isOn: Bool) {
        engineOption(option).wrappedValue = isOn
    }

    private static func engineOption(_ option: EngineOption) -> KeyboardSetting<Bool> { KeyboardSetting(option.id) }

    /// Offer half-width katakana among the conversion candidates, after the full-width katakana (on unless turned off)
    @KeyboardSetting("halfWidthKatakana", standard: true)
    static var halfWidthKatakana: Bool

    /// Move to the next keyboard in fields for one-time codes, where iOS's own keyboard offers the code (off unless turned on)
    @KeyboardSetting("leavesOneTimeCodeFields")
    static var leavesOneTimeCodeFields: Bool

    /// Put composing text back when a search field loses it (on unless turned off). See SearchTextRestoration
    @KeyboardSetting("restoresSearchText", standard: true)
    static var restoresSearchText: Bool

    /// Show a row of digits (1–0) above the QWERTY letters. The keyboard grows by one row (off unless turned on)
    @KeyboardSetting("qwertyNumberRow")
    static var qwertyNumberRow: Bool

    /// Show that row only on wide screens (off unless turned on)
    @KeyboardSetting("qwertyNumberRowWideOnly")
    static var qwertyNumberRowWideOnly: Bool

    /// Flick down on the QWERTY top letter row to enter digits (off unless turned on)
    @KeyboardSetting("qwertyFlickDigits")
    static var qwertyFlickDigits: Bool

    /// Flick up on a QWERTY letter key to enter its uppercase letter (off unless turned on, like the digits)
    @KeyboardSetting("qwertyFlickUppercase")
    static var qwertyFlickUppercase: Bool

    /// The symbols on the keys of the QWERTY numbers/symbols pages (only the changed keys are stored)
    @KeyboardSetting(
        "symbolLayout", standard: SymbolLayout(),
        saved: { $0.changes.isEmpty ? nil : $0.changes }, value: { SymbolLayout(changes: $0) }
    )
    static var symbolLayout: SymbolLayout

    /// The symbols on the flicks of the kana and QWERTY letter keys (only the changed places are stored)
    @KeyboardSetting(
        "flickSymbols", standard: FlickSymbols(),
        saved: { $0.changes.isEmpty ? nil : $0.changes }, value: { FlickSymbols(changes: $0) }
    )
    static var flickSymbols: FlickSymbols

    /// Show the symbols entered by flicking small on the kana and QWERTY letter keys (off unless turned on)
    @KeyboardSetting("flickSymbolHints")
    static var flickSymbolHints: Bool

    /// Where the function keys are (only the keyboards with moved keys are stored)
    @KeyboardSetting(
        "functionKeyLayout", standard: FunctionKeyLayout(),
        saved: { $0.changes.isEmpty ? nil : $0.changes }, value: { FunctionKeyLayout(changes: $0) }
    )
    static var functionKeyLayout: FunctionKeyLayout

    // MARK: - Flick sensitivity (character keys)

    /// The distance (pt) beyond which moving the finger on a character key counts as a flick, for keys without their own setting
    @KeyboardSetting("flickDistance", standard: FlickSensitivity.defaultDistance, range: FlickSensitivity.range, step: FlickSensitivity.step)
    static var flickDistance: Double

    /// The time (ms) within which letting go of a character key counts as a tap even if the finger moved a little past the
    /// flick distance (QuickTap). 0 is off
    @KeyboardSetting("quickTapTime", standard: QuickTap.defaultTime, range: QuickTap.range, step: QuickTap.step)
    static var quickTapTime: Double

    /// Where the handle that moves the cursor is (CursorHandle, CursorRow)
    enum CursorHandlePlace: String, CaseIterable, Identifiable {
        case none
        /// In the middle of the candidate strip, while there are no candidates
        case candidates
        /// In a thin row of its own between the candidates and the keys, always there. The keyboard grows by it
        case row

        var id: String { rawValue }

        var title: String {
            switch self {
            case .none: "出さない"
            case .candidates: "候補の欄"
            case .row: "候補とキーの間"
            }
        }
    }

    @KeyboardSetting("cursorHandlePlace", standard: .candidates, choices: CursorHandlePlace.allCases)
    static var cursorHandlePlace: CursorHandlePlace

    /// The height (pt) of the handle's own row
    static let cursorRowHeightRange: ClosedRange<Double> = 10...32

    @KeyboardSetting("cursorRowHeight", standard: 18, range: cursorRowHeightRange, step: 1)
    static var cursorRowHeight: Double

    /// What is drawn in the handle's own row
    enum CursorRowLook: String, CaseIterable, Identifiable {
        /// An upright bar between two arrows
        case arrows
        /// Lines that go along with the finger, one for each character
        case scale
        /// Dots that swell near the finger
        case dots

        var id: String { rawValue }

        var title: String {
            switch self {
            case .arrows: "矢印"
            case .scale: "目盛り"
            case .dots: "点"
            }
        }
    }

    @KeyboardSetting("cursorRowLook", standard: .arrows, choices: CursorRowLook.allCases)
    static var cursorRowLook: CursorRowLook

    /// Swiping sideways on the space key moves the cursor (KeySwipe). Off unless turned on: nothing on the key shows it
    @KeyboardSetting("spaceSwipeMovesCursor")
    static var spaceSwipeMovesCursor: Bool

    /// The distance (pt) the finger moves on the handle or the space key for each character
    static let cursorSwipeStepRange: ClosedRange<Double> = 4...24

    @KeyboardSetting("cursorSwipeStep", standard: 10, range: cursorSwipeStepRange, step: 1)
    static var cursorSwipeStep: Double

    /// Per-key distances, by key ID (FlickSensitivity.keyID). Keys not in it use flickDistance
    @KeyboardSetting(
        "flickDistanceOverrides", standard: [:],
        load: { place in
            let stored = place.defaults.dictionary(forKey: place.key) ?? [:]
            var values = stored.compactMapValues { ($0 as? NSNumber)?.doubleValue }
                .filter { FlickSensitivity.isValid($0.value, for: $0.key) }
            if values[FlickSensitivity.deleteKeyID] == nil, let legacy = legacyDeleteFlickDistance(in: place.storage) {
                values[FlickSensitivity.deleteKeyID] = legacy
            }
            return values
        },
        store: { new, place in
            let values = Dictionary(uniqueKeysWithValues: new
                .filter { FlickSensitivity.allKeyIDs.contains($0.key) }
                .map { ($0.key, FlickSensitivity.clamped($0.value, for: $0.key)) })
            // What is being saved was read together with the old delete setting, so that one can go now
            place.defaults.removeObject(forKey: place.storage.key(legacyDeleteFlickDistanceKey))
            if values.isEmpty {
                place.defaults.removeObject(forKey: place.key)
            } else {
                place.defaults.set(values, forKey: place.key)
            }
        },
        toFile: { $0.isEmpty ? nil : .object($0.mapValues(SettingValue.number)) },
        // Keep only keys that exist and values within the range
        fromFile: { value in
            value.decoded([String: Double].self)?.filter {
                FlickSensitivity.allKeyIDs.contains($0.key) && FlickSensitivity.isValid($0.value, for: $0.key)
            }
        }
    )
    static var flickDistanceOverrides: [String: Double]

    /// The distance for a key (its own setting, or the setting for all keys; the delete key has its own default instead)
    static func flickDistance(for keyID: String?) -> Double {
        if let keyID, let value = flickDistanceOverrides[keyID] {
            return value
        }
        return keyID == FlickSensitivity.deleteKeyID ? FlickSensitivity.deleteDefaultDistance : flickDistance
    }

    /// Where the delete key's line-delete distance was kept before it became a per-key flick setting
    private static let legacyDeleteFlickDistanceKey = "deleteFlickDistance"

    /// Before 1.1 the delete key's distance was a setting of its own (16/32/48/64). A changed value counts as the delete key's
    /// per-key setting until the per-key settings are next saved, which drops the old value.
    /// It is read, not moved, so the keyboard sees it even without Full Access (the App Group is read-only to it then)
    private static func legacyDeleteFlickDistance(in storage: KanariaStorage) -> Double? {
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
