import XCTest
@testable import AppTestHost

/// The arrangement of the QWERTY numbers/symbols pages
final class SymbolLayoutTests: XCTestCase {
    private let minus = SymbolLayout.Position(page: 0, row: 1, column: 0)
    private let plus = SymbolLayout.Position(page: 1, row: 0, column: 8)

    override func tearDown() {
        KeyboardSettings.symbolLayout = SymbolLayout()
    }

    func testDefaultHasNoChanges() {
        let layout = SymbolLayout()
        XCTAssertEqual(layout.changes, [:])
        XCTAssertEqual(layout.missingSymbols, [])
        XCTAssertEqual(layout[minus].center, "-")
        XCTAssertEqual(layout[plus].center, "+")
        XCTAssertEqual(SymbolLayout.allPositions.count, 53)
        XCTAssertEqual(Set(SymbolLayout.allPositions.map(\.id)).count, 53)
    }

    func testSwapAcrossPagesMovesFlicksAndSwappingBackLeavesNoChange() throws {
        var layout = SymbolLayout()
        layout[plus] = try XCTUnwrap(layout[plus].setting("±", direction: 2))
        layout[plus] = try XCTUnwrap(layout[plus].setting("", direction: 2))
        XCTAssertEqual(layout.changes, [:], "元の記号に戻したキーは変更に数えない")
        layout[plus] = try XCTUnwrap(layout[plus].setting("±", direction: 2))
        layout.swap(minus, plus)
        XCTAssertEqual(layout[minus].labels, ["+", "", "±", "", ""])
        XCTAssertEqual(layout[plus].labels, ["-", "", "", "", ""])
        XCTAssertEqual(layout.missingSymbols, [])
        layout.swap(minus, plus)
        XCTAssertFalse(layout.isChanged(minus))
        layout.reset(plus)
        XCTAssertEqual(layout, SymbolLayout())
    }

    func testReplacedSymbolIsReportedMissing() throws {
        var layout = SymbolLayout()
        layout[minus] = try XCTUnwrap(layout[minus].setting("+", direction: 0))
        XCTAssertEqual(layout.missingSymbols, ["-"])
        // On a flick it is on a key again
        layout[minus] = try XCTUnwrap(layout[minus].setting("-", direction: 4))
        XCTAssertEqual(layout.missingSymbols, [])
    }

    func testOnlyOneVisibleCharacterIsAllowed() {
        for symbol in ["+", "「", "a", "が", "👍", "👨‍👩‍👧"] {
            XCTAssertTrue(SymbolLayout.isSymbol(symbol), symbol)
        }
        for text in ["", " ", "　", "\n", "ab", "\u{200B}"] {
            XCTAssertFalse(SymbolLayout.isSymbol(text), text.debugDescription)
        }
        XCTAssertNil(SymbolLayout.Key("+").setting("", direction: 0), "タップの記号は空にできない")
        XCTAssertNil(SymbolLayout.Key(labels: ["+"]))
    }

    func testStoredInTheAppGroupOnlyWhenChanged() {
        var layout = SymbolLayout()
        layout.swap(minus, plus)
        KeyboardSettings.symbolLayout = layout
        XCTAssertNotNil(AppGroup.defaults.data(forKey: "keyboard.symbolLayout"))
        XCTAssertEqual(KeyboardSettings.symbolLayout, layout)
        KeyboardSettings.symbolLayout = SymbolLayout()
        XCTAssertNil(AppGroup.defaults.object(forKey: "keyboard.symbolLayout"))
    }
}
