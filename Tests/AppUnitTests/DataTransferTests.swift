import Conversion
import XCTest
@testable import AppTestHost

/// Files for carrying keyboard data over to another device or app
enum ReadErrorKind: Equatable {
    case tooLarge, notBackup, newerVersion, other

    init(_ error: Error) {
        switch error as? BackupFile.ReadError {
        case .tooLarge: self = .tooLarge
        case .notBackup: self = .notBackup
        case .newerVersion: self = .newerVersion
        case nil: self = .other
        }
    }
}

func assertReadError<T>(
    _ kind: ReadErrorKind, _ expression: @autoclosure () throws -> T, _ message: String = "",
    file: StaticString = #filePath, line: UInt = #line
) {
    XCTAssertThrowsError(try expression(), message, file: file, line: line) { error in
        XCTAssertEqual(ReadErrorKind(error), kind, "\(message): \(error)", file: file, line: line)
    }
}

/// The settings in a file by name, for the tests
extension KeyboardBackup.Settings {
    init(accentColor: String?, wideAlignment: String?, deleteFlickDistance: Double?) {
        self.init(values: [:])
        self.accentColor = accentColor
        self.wideAlignment = wideAlignment
        self[Self.legacyDeleteDistanceKey] = deleteFlickDistance
    }

    private subscript<T: Codable>(key: String) -> T? {
        get { values[key]?.decoded(T.self) }
        set { values[key] = newValue.flatMap { SettingValue(encoding: $0) } }
    }

    var accentColor: String? { get { self["accentColor"] } set { self["accentColor"] = newValue } }
    var wideAlignment: String? { get { self["wideAlignment"] } set { self["wideAlignment"] = newValue } }
    var qwertyWideAlignment: String? { get { self["qwertyWideAlignment"] } set { self["qwertyWideAlignment"] = newValue } }
    var outerAlignment: String? { get { self["outerAlignment"] } set { self["outerAlignment"] = newValue } }
    var qwertyOuterAlignment: String? { get { self["qwertyOuterAlignment"] } set { self["qwertyOuterAlignment"] = newValue } }
    var layouts: String? { get { self["layouts"] } set { self["layouts"] = newValue } }
    var learningMode: String? { get { self["learningMode"] } set { self["learningMode"] = newValue } }
    var pausedLearningMode: String? { get { self["pausedLearningMode"] } set { self["pausedLearningMode"] = newValue } }
    var keyStyle: String? { get { self["keyStyle"] } set { self["keyStyle"] = newValue } }
    var outerWidth: Double? { get { self["outerWidth"] } set { self["outerWidth"] = newValue } }
    var qwertyOuterWidth: Double? { get { self["qwertyOuterWidth"] } set { self["qwertyOuterWidth"] = newValue } }
    var wideWidth: Double? { get { self["wideWidth"] } set { self["wideWidth"] = newValue } }
    var qwertyWideWidth: Double? { get { self["qwertyWideWidth"] } set { self["qwertyWideWidth"] = newValue } }
    var sideGap: Double? { get { self["sideGap"] } set { self["sideGap"] = newValue } }
    var qwertySideGap: Double? { get { self["qwertySideGap"] } set { self["qwertySideGap"] = newValue } }
    var keyHeightPercent: Double? { get { self["keyHeightPercent"] } set { self["keyHeightPercent"] = newValue } }
    var flickDistance: Double? { get { self["flickDistance"] } set { self["flickDistance"] = newValue } }
    var quickTapTime: Double? { get { self["quickTapTime"] } set { self["quickTapTime"] = newValue } }
    var qwertyNumberRowWideOnly: Bool? { get { self["qwertyNumberRowWideOnly"] } set { self["qwertyNumberRowWideOnly"] = newValue } }
    var qwertyFlickUppercase: Bool? { get { self["qwertyFlickUppercase"] } set { self["qwertyFlickUppercase"] = newValue } }
    var halfWidthKatakana: Bool? { get { self["halfWidthKatakana"] } set { self["halfWidthKatakana"] = newValue } }
    var leavesOneTimeCodeFields: Bool? { get { self["leavesOneTimeCodeFields"] } set { self["leavesOneTimeCodeFields"] = newValue } }
    var flickSymbolHints: Bool? { get { self["flickSymbolHints"] } set { self["flickSymbolHints"] = newValue } }
    var symbolLayout: [String: [String]]? { get { self["symbolLayout"] } set { self["symbolLayout"] = newValue } }
    var functionKeyLayout: [String: [String]]? { get { self["functionKeyLayout"] } set { self["functionKeyLayout"] = newValue } }
    var flickSymbols: [String: String]? { get { self["flickSymbols"] } set { self["flickSymbols"] = newValue } }
    var flickDistanceOverrides: [String: Double]? { get { self["flickDistanceOverrides"] } set { self["flickDistanceOverrides"] = newValue } }
}

final class KeyboardBackupTests: XCTestCase {
    override func tearDown() {
        KeyboardSettings.all.forEach { $0.reset() }
        SnippetStore.save([])
        UserDictionaryStore.save([])
    }

    func testSettingsOfVersion16AreCarriedOnlyWhenChanged() throws {
        let unchanged = try KeyboardBackup.decode(KeyboardBackup.current().fileData()).settings
        XCTAssertNil(unchanged.qwertyNumberRowWideOnly)
        XCTAssertNil(unchanged.keyHeightPercent)
        XCTAssertNil(unchanged.layouts)
        XCTAssertNil(unchanged.learningMode)
        XCTAssertNil(unchanged.pausedLearningMode)
        KeyboardSettings.qwertyNumberRowWideOnly = true
        KeyboardSettings.keyHeightPercent = 115
        KeyboardSettings.layouts = .flick
        KeyboardSettings.learningMode = .keep
        KeyboardSettings.pausedLearningMode = .ignore
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        tearDown()
        read.apply()
        XCTAssertTrue(KeyboardSettings.qwertyNumberRowWideOnly)
        XCTAssertEqual(KeyboardSettings.keyHeightPercent, 115)
        XCTAssertEqual(KeyboardSettings.layouts, .flick)
        XCTAssertEqual(KeyboardSettings.learningMode, .keep)
        XCTAssertEqual(KeyboardSettings.pausedLearningMode, .ignore)
    }

    func testInvalidSettingsOfVersion16AreDropped() throws {
        var backup = KeyboardBackup.current()
        backup.settings.keyHeightPercent = 300
        backup.settings.layouts = "dvorak"
        backup.settings.learningMode = "never"
        // The key would stop nothing
        backup.settings.pausedLearningMode = "learn"
        let read = try KeyboardBackup.decode(backup.fileData()).settings
        XCTAssertNil(read.keyHeightPercent)
        XCTAssertNil(read.layouts)
        XCTAssertNil(read.learningMode)
        XCTAssertNil(read.pausedLearningMode)
    }

    func testKeyStyleIsCarriedOnlyWhenNotStandard() throws {
        XCTAssertNil(try KeyboardBackup.decode(KeyboardBackup.current().fileData()).settings.keyStyle)
        KeyboardSettings.keyStyle = .outline
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        XCTAssertEqual(read.settings.keyStyle, "outline")
        KeyboardSettings.keyStyle = .standard
        read.apply()
        XCTAssertEqual(KeyboardSettings.keyStyle, .outline)
    }

    func testSymbolLayoutIsCarriedOnlyWhenChanged() throws {
        XCTAssertNil(try KeyboardBackup.decode(KeyboardBackup.current().fileData()).settings.symbolLayout)
        var layout = SymbolLayout()
        layout.swap(.init(page: 0, row: 1, column: 0), .init(page: 1, row: 0, column: 8))
        KeyboardSettings.symbolLayout = layout
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        KeyboardSettings.symbolLayout = SymbolLayout()
        read.apply()
        XCTAssertEqual(KeyboardSettings.symbolLayout, layout)
    }

    func testFunctionKeyLayoutIsCarriedOnlyWhenChanged() throws {
        XCTAssertNil(try KeyboardBackup.decode(KeyboardBackup.current().fileData()).settings.functionKeyLayout)
        var layout = FunctionKeyLayout()
        layout.swap(.switchTab, .globe, on: .qwerty)
        KeyboardSettings.functionKeyLayout = layout
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        KeyboardSettings.functionKeyLayout = FunctionKeyLayout()
        read.apply()
        XCTAssertEqual(KeyboardSettings.functionKeyLayout, layout)
    }

    /// An arrangement without the globe key would leave no way to the next keyboard
    func testFunctionKeyLayoutMissingAKeyIsNotImported() throws {
        var backup = KeyboardBackup.current()
        backup.settings.functionKeyLayout = ["qwerty": ["switch", "dismiss", "space", "left", "right", "enter"]]
        XCTAssertNil(try KeyboardBackup.decode(backup.fileData()).settings.functionKeyLayout)
    }

    func testInvalidSymbolKeysAreNotImported() throws {
        var backup = KeyboardBackup.current()
        backup.settings.symbolLayout = ["0-0-0": ["+", "", "", "", ""], "9-0-0": ["+", "", "", "", ""], "0-0-1": ["ab", "", "", "", ""]]
        XCTAssertEqual(try KeyboardBackup.decode(backup.fileData()).settings.symbolLayout, ["0-0-0": ["+", "", "", "", ""]])
        // Nothing valid: the current arrangement is kept
        backup.settings.symbolLayout = ["9-0-0": ["+", "", "", "", ""]]
        XCTAssertNil(try KeyboardBackup.decode(backup.fileData()).settings.symbolLayout)
    }

    /// Includes "tile", a look that is no longer offered: it reads as standard
    func testUnknownKeyStyleIsDropped() throws {
        var settings = KeyboardBackup.Settings(accentColor: nil, wideAlignment: nil, deleteFlickDistance: nil)
        settings.keyStyle = "tile"
        let read = try decode(backup(settings: settings))
        XCTAssertNil(read.settings.keyStyle)
        read.apply()
        XCTAssertEqual(KeyboardSettings.keyStyle, .standard)
    }

    func testQuickTapTimeIsCarriedOnlyWhenSet() throws {
        XCTAssertNil(try KeyboardBackup.decode(KeyboardBackup.current().fileData()).settings.quickTapTime)
        KeyboardSettings.quickTapTime = 80
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        XCTAssertEqual(read.settings.quickTapTime, 80)
        KeyboardSettings.quickTapTime = 0
        read.apply()
        XCTAssertEqual(KeyboardSettings.quickTapTime, 80)
    }

    func testQuickTapTimeOutsideTheRangeIsNotImported() throws {
        var backup = KeyboardBackup.current()
        backup.settings.quickTapTime = 500
        let read = try KeyboardBackup.decode(backup.fileData())
        XCTAssertNil(read.settings.quickTapTime)
    }

    func testQwertyFlickUppercaseIsCarriedOnlyWhenOn() throws {
        XCTAssertNil(try KeyboardBackup.decode(KeyboardBackup.current().fileData()).settings.qwertyFlickUppercase)
        KeyboardSettings.qwertyFlickUppercase = true
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        XCTAssertEqual(read.settings.qwertyFlickUppercase, true)
        KeyboardSettings.qwertyFlickUppercase = false
        read.apply()
        XCTAssertTrue(KeyboardSettings.qwertyFlickUppercase)
    }

    /// On by default, so only "off" goes in the file
    func testHalfWidthKatakanaIsCarriedOnlyWhenOff() throws {
        XCTAssertNil(try KeyboardBackup.decode(KeyboardBackup.current().fileData()).settings.halfWidthKatakana)
        KeyboardSettings.halfWidthKatakana = false
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        XCTAssertEqual(read.settings.halfWidthKatakana, false)
        KeyboardSettings.halfWidthKatakana = true
        read.apply()
        XCTAssertFalse(KeyboardSettings.halfWidthKatakana)
    }

    func testLeavingOneTimeCodeFieldsIsCarriedOnlyWhenOn() throws {
        XCTAssertNil(try KeyboardBackup.decode(KeyboardBackup.current().fileData()).settings.leavesOneTimeCodeFields)
        KeyboardSettings.leavesOneTimeCodeFields = true
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        XCTAssertEqual(read.settings.leavesOneTimeCodeFields, true)
        KeyboardSettings.leavesOneTimeCodeFields = false
        read.apply()
        XCTAssertTrue(KeyboardSettings.leavesOneTimeCodeFields)
    }

    func testFlickSensitivityIsCarriedOnlyWhenChanged() throws {
        var read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        XCTAssertNil(read.settings.flickDistance)
        XCTAssertNil(read.settings.flickDistanceOverrides)
        KeyboardSettings.flickDistance = 24
        KeyboardSettings.flickDistanceOverrides = ["kana/あ": 32, "qwerty/q": 10]
        read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        XCTAssertEqual(read.settings.flickDistance, 24)
        XCTAssertEqual(read.settings.flickDistanceOverrides, ["kana/あ": 32, "qwerty/q": 10])
        KeyboardSettings.flickDistance = FlickSensitivity.defaultDistance
        KeyboardSettings.flickDistanceOverrides = [:]
        read.apply()
        XCTAssertEqual(KeyboardSettings.flickDistance, 24)
        XCTAssertEqual(KeyboardSettings.flickDistanceOverrides, ["kana/あ": 32, "qwerty/q": 10])
    }

    func testInvalidFlickSensitivityIsDropped() throws {
        var settings = KeyboardBackup.Settings(accentColor: nil, wideAlignment: nil, deleteFlickDistance: nil)
        settings.flickDistance = 100
        settings.flickDistanceOverrides = ["kana/あ": 20, "kana/ぬ": 20, "unknown": 20, "kana/か": 2]
        let read = try decode(backup(settings: settings))
        XCTAssertNil(read.settings.flickDistance)
        // "ぬ" is not a key's center character, so it has no setting of its own
        XCTAssertEqual(read.settings.flickDistanceOverrides, ["kana/あ": 20])
    }

    func testQwertyAlignmentIsCarriedOnlyWhenChosen() throws {
        KeyboardSettings.wideAlignment = .trailing
        XCTAssertNil(try KeyboardBackup.decode(KeyboardBackup.current().fileData()).settings.qwertyWideAlignment)
        KeyboardSettings.qwertyWideAlignment = .stretch
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        XCTAssertEqual(read.settings.qwertyWideAlignment, "stretch")
        KeyboardSettings.qwertyWideAlignmentIfSet = nil
        read.apply()
        XCTAssertEqual(KeyboardSettings.qwertyWideAlignment, .stretch)
    }

    func testOuterScreenIsCarriedOnlyWhenChanged() throws {
        var read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        XCTAssertNil(read.settings.outerAlignment)
        XCTAssertNil(read.settings.qwertyOuterAlignment)
        XCTAssertNil(read.settings.outerWidth)
        XCTAssertNil(read.settings.qwertyOuterWidth)
        KeyboardSettings.outerAlignment = .trailing
        KeyboardSettings.qwertyOuterAlignment = .stretch
        KeyboardSettings.outerWidth = 370
        KeyboardSettings.qwertyOuterWidth = 430
        let file = try KeyboardBackup.current().fileData()
        // A file without the settings keeps the current ones
        read.apply()
        XCTAssertEqual(KeyboardSettings.outerAlignment, .trailing)
        XCTAssertEqual(KeyboardSettings.outerWidth, 370)
        KeyboardSettings.outerAlignment = .stretch
        KeyboardSettings.qwertyOuterAlignmentIfSet = nil
        KeyboardSettings.outerWidth = KeyboardSettings.defaultOuterWidth
        KeyboardSettings.qwertyOuterWidthIfSet = nil
        read = try KeyboardBackup.decode(file)
        read.apply()
        XCTAssertEqual(KeyboardSettings.outerAlignment, .trailing)
        XCTAssertEqual(KeyboardSettings.qwertyOuterAlignmentIfSet, .stretch)
        XCTAssertEqual(KeyboardSettings.outerWidth, 370)
        XCTAssertEqual(KeyboardSettings.qwertyOuterWidthIfSet, 430)
    }

    func testWideWidthAndGapAreCarriedOnlyWhenChanged() throws {
        var read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        XCTAssertNil(read.settings.wideWidth)
        XCTAssertNil(read.settings.qwertyWideWidth)
        XCTAssertNil(read.settings.sideGap)
        XCTAssertNil(read.settings.qwertySideGap)
        KeyboardSettings.wideWidth = 520
        KeyboardSettings.qwertyWideWidth = 640
        KeyboardSettings.sideGap = 80
        KeyboardSettings.qwertySideGap = 200
        read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        KeyboardSettings.wideWidth = KeyboardSettings.defaultWideWidth
        KeyboardSettings.qwertyWideWidthIfSet = nil
        KeyboardSettings.sideGap = KeyboardSettings.defaultSideGap
        KeyboardSettings.qwertySideGapIfSet = nil
        read.apply()
        XCTAssertEqual(KeyboardSettings.wideWidth, 520)
        XCTAssertEqual(KeyboardSettings.qwertyWideWidthIfSet, 640)
        XCTAssertEqual(KeyboardSettings.sideGap, 80)
        XCTAssertEqual(KeyboardSettings.qwertySideGapIfSet, 200)
    }

    func testInvalidWideWidthAndGapAreDropped() throws {
        var settings = KeyboardBackup.Settings(accentColor: nil, wideAlignment: nil, deleteFlickDistance: nil)
        settings.wideWidth = 330
        settings.qwertyWideWidth = 710
        settings.sideGap = 0
        settings.qwertySideGap = 310
        let read = try decode(backup(settings: settings))
        XCTAssertNil(read.settings.wideWidth)
        XCTAssertNil(read.settings.qwertyWideWidth)
        XCTAssertNil(read.settings.sideGap)
        XCTAssertNil(read.settings.qwertySideGap)
    }

    func testInvalidOuterScreenValuesAreDropped() throws {
        var settings = KeyboardBackup.Settings(accentColor: nil, wideAlignment: nil, deleteFlickDistance: nil)
        settings.outerAlignment = "both"
        settings.qwertyOuterAlignment = "diagonal"
        settings.outerWidth = 200
        settings.qwertyOuterWidth = 500
        let read = try decode(backup(settings: settings))
        XCTAssertNil(read.settings.outerAlignment)
        XCTAssertNil(read.settings.qwertyOuterAlignment)
        XCTAssertNil(read.settings.outerWidth)
        XCTAssertNil(read.settings.qwertyOuterWidth)
    }

    private func backup(
        kind: String = "keyboard", version: Int = 1, snippets: [String] = ["a"],
        settings: KeyboardBackup.Settings = .init(accentColor: "34C759", wideAlignment: "leading", deleteFlickDistance: 48),
        words: [KeyboardBackup.Word]? = nil
    ) -> KeyboardBackup {
        KeyboardBackup(
            kind: kind, version: version, exportedAt: 1_768_003_200, snippets: snippets, settings: settings, userDictionary: words
        )
    }

    private func decode(_ backup: KeyboardBackup) throws -> KeyboardBackup {
        try KeyboardBackup.decode(JSONEncoder().encode(backup))
    }

    func testRoundTripOfCurrentData() throws {
        SnippetStore.save([Snippet(text: "おはよう"), Snippet(text: "1行目\n2行目")])
        KeyboardSettings.accentColor = "FF9500"
        KeyboardSettings.wideAlignment = .trailing
        KeyboardSettings.deleteFlickDistance = 64
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        XCTAssertEqual(read.kind, "keyboard")
        XCTAssertEqual(read.snippets, ["おはよう", "1行目\n2行目"])
        var expected = KeyboardBackup.Settings(accentColor: "FF9500", wideAlignment: "trailing", deleteFlickDistance: nil)
        expected.flickDistanceOverrides = ["delete": 64]
        XCTAssertEqual(read.settings, expected)
    }

    /// A file from before 1.1 has the delete key's distance on its own. It becomes the delete key's per-key setting
    func testLegacyDeleteDistanceInFileIsApplied() throws {
        var settings = KeyboardBackup.Settings(accentColor: nil, wideAlignment: nil, deleteFlickDistance: 48)
        settings.flickDistanceOverrides = ["kana/あ": 20]
        try decode(backup(settings: settings)).apply()
        XCTAssertEqual(KeyboardSettings.flickDistanceOverrides, ["delete": 48, "kana/あ": 20])
        // A newer file's own value for the delete key wins
        settings.flickDistanceOverrides = ["delete": 56]
        try decode(backup(settings: settings)).apply()
        XCTAssertEqual(KeyboardSettings.flickDistanceOverrides, ["delete": 56])
    }

    func testWrongKindIsNotBackup() {
        assertReadError(.notBackup, try decode(backup(kind: "fortuneMeal")))
        assertReadError(.notBackup, try KeyboardBackup.decode(Data("{}".utf8)))
        // When a Gohan Kuji file (from Capsulets) is chosen by mistake
        let meal = Data(#"{"version":1,"meals":[{"name":"a"}],"presets":[]}"#.utf8)
        assertReadError(.notBackup, try KeyboardBackup.decode(meal))
    }

    func testVersion() {
        assertReadError(.notBackup, try decode(backup(version: 0)))
        // The version written is 2 (the version with the user dictionary). Newer versions (3 and above) are not read
        XCTAssertEqual(KeyboardBackup.currentVersion, 2)
        assertReadError(.newerVersion, try decode(backup(version: KeyboardBackup.currentVersion + 1)))
        assertReadError(.newerVersion, try decode(backup(version: 3)))
        assertReadError(.newerVersion, try decode(backup(version: 99)))
        // Versions 1 and 2 can be read. After reading, it becomes the current version
        XCTAssertEqual(try decode(backup(version: 1)).version, KeyboardBackup.currentVersion)
        XCTAssertEqual(try decode(backup(version: 2)).version, KeyboardBackup.currentVersion)
    }

    func testExportedFileUsesCurrentVersion() throws {
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: KeyboardBackup.current().fileData()) as? [String: Any])
        XCTAssertEqual(object["version"] as? Int, 2)
    }

    // MARK: - User dictionary

    /// A version 1 file (no words field)
    private let version1File = """
    {"kind":"keyboard","version":1,"exportedAt":1768003200,"snippets":["おはよう"],
     "settings":{"accentColor":"34C759","wideAlignment":"leading","deleteFlickDistance":48}}
    """

    func testVersion1FileIsReadWithoutWords() throws {
        let read = try KeyboardBackup.decode(Data(version1File.utf8))
        XCTAssertEqual(read.snippets, ["おはよう"])
        XCTAssertNil(read.userDictionary)
        XCTAssertEqual(read.settings, .init(accentColor: "34C759", wideAlignment: "leading", deleteFlickDistance: 48))
        XCTAssertEqual(read.newWordCount(existing: []), 0)
    }

    /// Importing a version 1 file does not erase the current words
    func testApplyingVersion1FileKeepsExistingWords() throws {
        let words = [UserDictionaryEntry(word: "札幌", reading: "さっぽろ")]
        UserDictionaryStore.save(words)
        try KeyboardBackup.decode(Data(version1File.utf8)).apply()
        XCTAssertEqual(UserDictionaryStore.load(), words)
        XCTAssertEqual(SnippetStore.load().map(\.text), ["おはよう"])
    }

    func testWordsRoundTripThroughVersion2File() throws {
        UserDictionaryStore.save([
            UserDictionaryEntry(word: "札幌市東区", reading: "さっぽろしひがしく"),
            UserDictionaryEntry(word: "ラーメン", reading: "らーめん"),
        ])
        let file = try KeyboardBackup.current().fileData()
        let read = try KeyboardBackup.decode(file)
        XCTAssertEqual(read.userDictionary, [
            .init(word: "札幌市東区", reading: "さっぽろしひがしく"), .init(word: "ラーメン", reading: "らーめん"),
        ])
        // IDs are not exported
        let json = try XCTUnwrap(String(data: file, encoding: .utf8))
        XCTAssertFalse(json.contains("\"id\""), "単語に ID を入れない")
        // Import into another device (an empty state)
        UserDictionaryStore.save([])
        XCTAssertEqual(read.newWordCount(existing: []), 2)
        read.apply()
        let loaded = UserDictionaryStore.load()
        XCTAssertEqual(loaded.map(\.word), ["札幌市東区", "ラーメン"])
        XCTAssertEqual(loaded.map(\.reading), ["さっぽろしひがしく", "らーめん"])
    }

    func testApplyAddsOnlyNewWordsAndKeepsExistingOnes() throws {
        let existing = UserDictionaryEntry(word: "札幌", reading: "さっぽろ")
        UserDictionaryStore.save([existing])
        let read = try decode(backup(version: 2, words: [.init(word: "札幌", reading: "さっぽろ"), .init(word: "函館", reading: "はこだて")]))
        XCTAssertEqual(read.newWordCount(existing: UserDictionaryStore.load()), 1)
        read.apply()
        XCTAssertEqual(UserDictionaryStore.load().map(\.word), ["札幌", "函館"])
        XCTAssertEqual(UserDictionaryStore.load().first, existing)
        // Importing twice does not add more
        read.apply()
        XCTAssertEqual(UserDictionaryStore.load().map(\.word), ["札幌", "函館"])
        XCTAssertEqual(read.newWordCount(existing: UserDictionaryStore.load()), 0)
    }

    func testEmptyWordListInVersion2FileKeepsExistingWords() throws {
        UserDictionaryStore.save([UserDictionaryEntry(word: "札幌", reading: "さっぽろ")])
        try decode(backup(version: 2, words: [])).apply()
        XCTAssertEqual(UserDictionaryStore.load().map(\.word), ["札幌"])
    }

    func testBadWordsInFileAreDropped() throws {
        let read = try decode(backup(version: 2, words: [
            .init(word: "良い", reading: "よい"),
            .init(word: "", reading: "あ"),
            .init(word: "英字", reading: "abc"),
            .init(word: "良い", reading: "よい"),
            .init(word: "ラーメン", reading: "ラーメン"),
            .init(word: "改行\nあり", reading: "あ"),
        ]))
        XCTAssertEqual(read.userDictionary, [.init(word: "良い", reading: "よい"), .init(word: "ラーメン", reading: "らーめん")])
    }

    func testTooManyWordsIsNotBackup() throws {
        let words = (0...UserDictionary.maxEntries).map { KeyboardBackup.Word(word: "w\($0)", reading: "あ") }
        assertReadError(.notBackup, try decode(backup(version: 2, words: words)), "単語が多すぎる")
        XCTAssertEqual(
            try decode(backup(version: 2, words: Array(words.dropLast()))).userDictionary?.count, UserDictionary.maxEntries
        )
    }

    func testNewerVersionWithWordsIsRejected() {
        assertReadError(.newerVersion, try decode(backup(version: 3, words: [.init(word: "札幌", reading: "さっぽろ")])))
    }

    func testLimits() throws {
        let many = (0...KeyboardBackup.maxSnippets).map { "\($0)" }
        assertReadError(.notBackup, try decode(backup(snippets: many)), "定型文が多すぎる")
        let long = String(repeating: "x", count: KeyboardBackup.maxSnippetLength + 1)
        assertReadError(.notBackup, try decode(backup(snippets: [long])), "定型文が長すぎる")
        XCTAssertEqual(try decode(backup(snippets: Array(many.dropLast()))).snippets.count, KeyboardBackup.maxSnippets)
        XCTAssertNoThrow(try decode(backup(snippets: [String(long.dropLast())])))
    }

    func testInvalidSettingValuesAreDropped() throws {
        let read = try decode(backup(settings: .init(accentColor: "123456", wideAlignment: "diagonal", deleteFlickDistance: 17)))
        XCTAssertEqual(read.settings, .init(accentColor: nil, wideAlignment: nil, deleteFlickDistance: nil))
        let valid = try decode(backup())
        XCTAssertEqual(valid.settings, .init(accentColor: "34C759", wideAlignment: "leading", deleteFlickDistance: 48))
    }

    func testEmptySnippetsAreDropped() throws {
        XCTAssertEqual(try decode(backup(snippets: ["", "a", "", "b"])).snippets, ["a", "b"])
    }

    func testSnippetCategoriesAreCarriedOver() throws {
        let snippets = [Snippet(text: "a", category: "仕事"), Snippet(text: "b"), Snippet(text: "c", category: "家")]
        SnippetStore.save(snippets)
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        // An older version reads the texts as before
        XCTAssertEqual(read.snippets, ["a", "b", "c"])
        // A snippet that is already there keeps its own category
        SnippetStore.save([Snippet(text: "c")])
        read.apply()
        XCTAssertEqual(SnippetStore.load().map(\.text), ["c", "a", "b"])
        XCTAssertEqual(SnippetStore.load().map(\.category), [nil, "仕事", nil])
        // Without categories, the file has nothing about them
        SnippetStore.save([Snippet(text: "a")])
        XCTAssertNil(KeyboardBackup.current().snippetCategories)
        // Names are cleaned up like in the app
        var backup = backup(snippets: ["a", "b"])
        backup.snippetCategories = ["a": " 仕事 ", "b": " "]
        XCTAssertEqual(try decode(backup).snippetCategories, ["a": "仕事"])
    }

    func testMergeKeepsExistingOrderAndAddsOnlyNewSnippets() {
        let existing = [Snippet(text: "a"), Snippet(text: "b")]
        let incoming = backup(snippets: ["b", "c", "c", "d"])
        let merged = incoming.mergedSnippets(into: existing)
        XCTAssertEqual(merged.map(\.text), ["a", "b", "c", "d"])
        // The current snippets keep their IDs as they are
        XCTAssertEqual(Array(merged.prefix(2)), existing)
        XCTAssertEqual(incoming.newSnippetCount(existing: existing), 2)
        XCTAssertEqual(backup(snippets: ["a"]).newSnippetCount(existing: existing), 0)
    }

    func testApplyAddsSnippetsAndReplacesSettings() throws {
        SnippetStore.save([Snippet(text: "a")])
        try decode(backup(snippets: ["a", "b"])).apply()
        XCTAssertEqual(SnippetStore.load().map(\.text), ["a", "b"])
        XCTAssertEqual(KeyboardSettings.accentColor, "34C759")
        XCTAssertEqual(KeyboardSettings.wideAlignment, .leading)
        XCTAssertEqual(KeyboardSettings.deleteFlickDistance, 48)
    }

    /// Settings that were not imported (because the values were abnormal) stay as the current settings
    func testApplyKeepsCurrentSettingsForDroppedValues() throws {
        KeyboardSettings.accentColor = "FF9500"
        KeyboardSettings.wideAlignment = .trailing
        KeyboardSettings.deleteFlickDistance = 64
        try decode(backup(snippets: [], settings: .init(accentColor: "zz", wideAlignment: nil, deleteFlickDistance: 1))).apply()
        XCTAssertEqual(KeyboardSettings.accentColor, "FF9500")
        XCTAssertEqual(KeyboardSettings.wideAlignment, .trailing)
        XCTAssertEqual(KeyboardSettings.deleteFlickDistance, 64)
        XCTAssertEqual(SnippetStore.load(), [])
    }
}

final class BackupFileTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func file(size: Int) throws -> URL {
        let url = directory.appending(path: "\(size).json")
        try Data(repeating: 0x20, count: size).write(to: url)
        return url
    }

    func testReadSizeLimit() throws {
        XCTAssertEqual(try BackupFile.read(file(size: 100), maxSize: 100).count, 100)
        XCTAssertEqual(try BackupFile.read(file(size: 0), maxSize: 100).count, 0)
        assertReadError(.tooLarge, try BackupFile.read(file(size: 101), maxSize: 100))
    }

    /// A file exported by the old Capsulets app (capsulets- prefix) is read the same way: the name is never checked
    func testFileWithOldCapsuletsNameIsStillRead() throws {
        let url = directory.appending(path: "capsulets-keyboard-2025-12-01.json")
        try Data(#"{"kind":"keyboard","version":1,"exportedAt":1768003200,"snippets":["a"],"settings":{"accentColor":"34C759","wideAlignment":"leading","deleteFlickDistance":48}}"#.utf8).write(to: url)
        let backup = try KeyboardBackup.decode(BackupFile.read(url, maxSize: 1000))
        XCTAssertEqual(backup.snippets, ["a"])
    }

    func testMissingFileThrows() {
        XCTAssertThrowsError(try BackupFile.read(directory.appending(path: "none.json"), maxSize: 100))
    }

    func testFilename() {
        let date = Date(timeIntervalSince1970: 1_764_547_200) // 2025-12-01 UTC
        XCTAssertTrue(BackupFile.filename("keyboard", date: date).hasPrefix("kanaria-keyboard-2025-1"))
        XCTAssertTrue(BackupFile.filename("keyboard", date: date).hasSuffix(".json"))
    }
}
