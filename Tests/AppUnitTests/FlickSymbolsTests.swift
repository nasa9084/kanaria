import XCTest
@testable import AppTestHost

/// The symbols of the flick keyboard and on the flicks of the QWERTY letter keys
final class FlickSymbolsTests: XCTestCase {
    private let yaLeft = FlickSymbols.Place(keyID: "kana/や", direction: 1)
    private let qDown = FlickSymbols.Place(keyID: "qwerty/q", direction: 4)

    /// The keys of the English and numbers pages
    private static let directPages: [(FlickSensitivity.Page, [[[String]]])] = [
        (.english, KanaTable.englishRows + [[KanaTable.quotes, KanaTable.englishPunctuation]]),
        (.number, KanaTable.numberRows + [[KanaTable.brackets, KanaTable.zero, KanaTable.dots]]),
    ]

    override func tearDown() {
        KeyboardSettings.flickSymbols = FlickSymbols()
        KeyboardSettings.flickSymbolHints = false
    }

    func testDefaultChangesNothing() {
        let symbols = FlickSymbols()
        for labels in KanaTable.kanaRows.joined() + [KanaTable.wa, KanaTable.punctuation] {
            XCTAssertEqual(symbols.labels(labels, page: .kana), labels)
        }
        for (page, rows) in Self.directPages {
            for labels in rows.joined() {
                XCTAssertEqual(symbols.labels(labels, page: page), labels)
            }
        }
        // 26 letters and 10 digits in four directions, 「 」 on や, and the 8 keys of symbols with their taps
        XCTAssertEqual(FlickSymbols.allPlaces.count, 36 * 4 + 2 + 8 * 5)
        XCTAssertEqual(Set(FlickSymbols.allPlaces.map(\.id)).count, FlickSymbols.allPlaces.count)
    }

    func testPunctuationIsTheFirstTwoPlacesOfItsKey() {
        var symbols = FlickSymbols()
        XCTAssertEqual(symbols.punctuation, "、。")
        for pair in FlickSymbols.punctuationPairs {
            symbols.setPunctuation(pair)
            XCTAssertEqual(symbols.punctuation, pair)
            XCTAssertEqual(symbols.labels(KanaTable.punctuation, page: .kana), pair.map(String.init) + ["？", "！", ""])
        }
        symbols.setPunctuation("、。")
        XCTAssertEqual(symbols, FlickSymbols())
        // Changed one by one: shown as it is
        symbols.set("・", at: .init(keyID: "kana/、", direction: 1), original: "。")
        XCTAssertEqual(symbols.punctuation, "、・")
        XCTAssertFalse(FlickSymbols.punctuationPairs.contains(symbols.punctuation))
    }

    func testOnlySymbolPlacesOfKanaCanBeChanged() {
        for keyID in ["kana/や", "kana/、"] {
            let labels = (KanaTable.kanaRows.joined() + [KanaTable.punctuation]).first { "kana/\($0[0])" == keyID } ?? []
            for direction in FlickSymbols.directions(of: keyID) {
                XCTAssertTrue(["「", "」", "、", "。", "？", "！", ""].contains(labels[direction]), "\(keyID) \(direction)")
            }
        }
        XCTAssertEqual(FlickSymbols.directions(of: "kana/あ"), [])
        XCTAssertEqual(FlickSymbols.directions(of: "kana/わ"), [])
        var symbols = FlickSymbols()
        symbols.set("(", at: .init(keyID: "kana/や", direction: 2), original: "ゆ")
        symbols.set("(", at: .init(keyID: "kana/あ", direction: 1), original: "い")
        XCTAssertEqual(symbols, FlickSymbols())
    }

    /// Every symbol of the English and numbers pages can be changed; the letters and digits cannot
    func testAllSymbolsOfEnglishAndNumberPagesCanBeChanged() {
        for (page, rows) in Self.directPages {
            for labels in rows.joined() {
                let directions = FlickSymbols.directions(of: FlickSensitivity.keyID(page: page, center: labels[0]))
                for (direction, label) in labels.enumerated() where !label.isEmpty {
                    let isSymbol = label.range(of: "^[a-z0-9]$", options: .regularExpression) == nil
                    XCTAssertEqual(directions.contains(direction), isSymbol, "\(page) \(label)")
                }
            }
        }
    }

    func testTapOfASymbolKeyCanBeChangedButNotRemoved() {
        let tap = FlickSymbols.Place(keyID: "english/.", direction: 0)
        var symbols = FlickSymbols()
        symbols.set("", at: tap, original: ".")
        XCTAssertEqual(symbols, FlickSymbols())
        XCTAssertEqual(FlickSymbols(changes: [tap.id: ""]), FlickSymbols())
        symbols.set("…", at: tap, original: ".")
        XCTAssertEqual(symbols.labels(KanaTable.englishPunctuation, page: .english), ["…", ",", "?", "!", ""])
        // The "." of the other pages is another key
        XCTAssertEqual(symbols.labels(KanaTable.dots, page: .number), KanaTable.dots)
        // A digit cannot be changed, only its flicks
        symbols.set("+", at: .init(keyID: "number/1", direction: 0), original: "1")
        symbols.set("★", at: .init(keyID: "number/1", direction: 4), original: "")
        XCTAssertEqual(symbols.labels(["1", "☆", "♪", "→", ""], page: .number), ["1", "☆", "♪", "→", "★"])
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
        XCTAssertEqual(FlickSymbols.symbolKeyTitle(KanaTable.quotes), "'\"()")
        XCTAssertEqual(FlickSymbols.symbolKeyTitle(KanaTable.dots), ".,-/")
        XCTAssertEqual(FlickSymbols.symbolKeyTitle([".", ",", "-", "/", "+"]), ".,-/+")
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
