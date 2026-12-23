import XCTest
@testable import AppTestHost

/// The symbols on the flicks of the kana and QWERTY letter keys
final class FlickSymbolsTests: XCTestCase {
    private let yaLeft = FlickSymbols.Place(keyID: "kana/や", direction: 1)
    private let qDown = FlickSymbols.Place(keyID: "qwerty/q", direction: 4)

    override func tearDown() {
        KeyboardSettings.flickSymbols = FlickSymbols()
        KeyboardSettings.flickSymbolHints = false
    }

    func testDefaultChangesNothing() {
        let symbols = FlickSymbols()
        for labels in KanaTable.kanaRows.joined() + [KanaTable.wa, KanaTable.punctuation] {
            XCTAssertEqual(symbols.labels(labels, page: .kana), labels)
        }
        // 26 letters and "." in four directions, 「 」 on や, and 。？！ on 、
        XCTAssertEqual(FlickSymbols.allPlaces.count, 27 * 4 + 2 + 3)
        XCTAssertEqual(Set(FlickSymbols.allPlaces.map(\.id)).count, FlickSymbols.allPlaces.count)
    }

    func testOnlySymbolPlacesOfKanaCanBeChanged() {
        for keyID in ["kana/や", "kana/、"] {
            let labels = (KanaTable.kanaRows.joined() + [KanaTable.punctuation]).first { "kana/\($0[0])" == keyID } ?? []
            for direction in FlickSymbols.directions(of: keyID) {
                XCTAssertTrue(["「", "」", "。", "？", "！"].contains(labels[direction]), "\(keyID) \(direction)")
            }
        }
        XCTAssertEqual(FlickSymbols.directions(of: "kana/あ"), [])
        XCTAssertEqual(FlickSymbols.directions(of: "kana/わ"), [])
        var symbols = FlickSymbols()
        symbols.set("(", at: .init(keyID: "kana/や", direction: 2), original: "ゆ")
        symbols.set("(", at: .init(keyID: "kana/あ", direction: 1), original: "い")
        XCTAssertEqual(symbols, FlickSymbols())
    }

    func testChangeAndReset() {
        var symbols = FlickSymbols()
        symbols.set("(", at: yaLeft, original: "「")
        XCTAssertEqual(symbols.labels(["や", "「", "ゆ", "」", "よ"], page: .kana), ["や", "(", "ゆ", "」", "よ"])
        XCTAssertTrue(symbols.isChanged("kana/や"))
        symbols.set("「", at: yaLeft, original: "「")
        XCTAssertEqual(symbols.changes, [:], "元の記号に戻したら変更に数えない")
        symbols.set("(", at: yaLeft, original: "「")
        symbols.reset("kana/や")
        XCTAssertEqual(symbols, FlickSymbols())
    }

    func testQwertyChangeWinsOverTheDigitAndCanRemoveIt() {
        let original = FlickSymbols.qwertyOriginal(key: "q", digits: true, uppercase: true)
        XCTAssertEqual(original, ["q", "", "Q", "", "1"])
        var symbols = FlickSymbols()
        symbols.set("!", at: qDown, original: original[4])
        XCTAssertEqual(symbols.labels(original, page: .qwerty), ["q", "", "Q", "", "!"])
        symbols.set("", at: qDown, original: original[4])
        XCTAssertEqual(symbols.labels(original, page: .qwerty), ["q", "", "Q", "", ""])
        // A digit is only on the top row, and "." has its punctuation whatever the settings are
        XCTAssertEqual(FlickSymbols.qwertyOriginal(key: "a", digits: true, uppercase: false), ["a", "", "", "", ""])
        XCTAssertEqual(FlickSymbols.qwertyOriginal(key: ".", digits: true, uppercase: true), [".", ",", ":", "", ";"])
    }

    func testHints() {
        XCTAssertEqual(FlickSymbols.kanaHint(["や", "「", "ゆ", "」", "よ"]), "「」")
        XCTAssertNil(FlickSymbols.kanaHint(["あ", "い", "う", "え", "お"]))
        XCTAssertEqual(FlickSymbols.hint([".", ",", ":", "", ";"]), ",:;")
        XCTAssertEqual(FlickSymbols.hint(["q", "@", "Q", "", "1"]), "@1", "大文字は出さない")
        XCTAssertNil(FlickSymbols.hint(["a", "", "A", "", ""]))
        XCTAssertEqual(FlickSymbols.punctuationTitle(KanaTable.punctuation), "、。?!")
        XCTAssertEqual(FlickSymbols.punctuationTitle(["、", "。", "…", "！", ""]), "、。…!")
    }

    func testStoredOnlyWhenChanged() {
        var symbols = FlickSymbols()
        symbols.set("(", at: yaLeft, original: "「")
        KeyboardSettings.flickSymbols = symbols
        XCTAssertEqual(KeyboardSettings.flickSymbols, symbols)
        KeyboardSettings.flickSymbols = FlickSymbols()
        XCTAssertNil(AppGroup.defaults.object(forKey: "keyboard.flickSymbols"))
    }

    func testCarriedInTheDataFileOnlyWhenChanged() throws {
        let unchanged = try KeyboardBackup.decode(KeyboardBackup.current().fileData()).settings
        XCTAssertNil(unchanged.flickSymbols)
        XCTAssertNil(unchanged.flickSymbolHints)
        var symbols = FlickSymbols()
        symbols.set("(", at: yaLeft, original: "「")
        symbols.set("", at: .init(keyID: "qwerty/.", direction: 1), original: ",")
        KeyboardSettings.flickSymbols = symbols
        KeyboardSettings.flickSymbolHints = true
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        KeyboardSettings.flickSymbols = FlickSymbols()
        KeyboardSettings.flickSymbolHints = false
        read.apply()
        XCTAssertEqual(KeyboardSettings.flickSymbols, symbols)
        XCTAssertTrue(KeyboardSettings.flickSymbolHints)
    }

    func testInvalidPlacesAreNotImported() throws {
        var backup = KeyboardBackup.current()
        backup.settings.flickSymbols = ["kana/や/1": "(", "kana/や/2": "(", "qwerty/q/1": "ab", "qwerty/1/1": "+", "x": "+"]
        XCTAssertEqual(try KeyboardBackup.decode(backup.fileData()).settings.flickSymbols, ["kana/や/1": "("])
    }
}
