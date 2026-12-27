import XCTest
@testable import AppTestHost

/// The places of the function keys (flick's side columns and QWERTY's bottom row)
final class FunctionKeyLayoutTests: XCTestCase {
    override func tearDown() {
        KeyboardSettings.functionKeyLayout = FunctionKeyLayout()
    }

    func testDefault() {
        let layout = FunctionKeyLayout()
        XCTAssertEqual(layout.leftColumn, [.dismiss, .cursorLeft, .switchTab, .globe])
        XCTAssertEqual(layout.rightColumn, [.delete, .cursorRight, .space, .enter])
        XCTAssertEqual(layout[.qwerty], [.switchTab, .globe, .dismiss, .space, .cursorLeft, .cursorRight, .enter])
        XCTAssertTrue(layout.changes.isEmpty)
    }

    func testSwapAndReset() {
        var layout = FunctionKeyLayout()
        layout.swap(.switchTab, .globe, on: .qwerty)
        XCTAssertEqual(layout[.qwerty].first, .globe)
        XCTAssertFalse(layout.isChanged(.flick))
        XCTAssertEqual(Array(layout.changes.keys), ["qwerty"])
        // The delete key is not in QWERTY's bottom row
        let before = layout
        layout.swap(.delete, .globe, on: .qwerty)
        XCTAssertEqual(layout, before)
        layout.reset(.qwerty)
        XCTAssertEqual(layout, FunctionKeyLayout())
    }

    /// The sides trade places, but the arrows keep pointing outward
    func testMirror() {
        var layout = FunctionKeyLayout()
        layout.mirror(.flick)
        XCTAssertEqual(layout.leftColumn, [.delete, .cursorLeft, .space, .enter])
        XCTAssertEqual(layout.rightColumn, [.dismiss, .cursorRight, .switchTab, .globe])
        layout.mirror(.qwerty)
        XCTAssertEqual(layout[.qwerty], [.enter, .cursorLeft, .cursorRight, .space, .dismiss, .globe, .switchTab])
        layout.mirror(.flick)
        layout.mirror(.qwerty)
        XCTAssertEqual(layout, FunctionKeyLayout())
    }

    func testMirrorKeepsArrowsInOneColumnInOrder() {
        var layout = FunctionKeyLayout()
        layout.swap(.cursorRight, .dismiss, on: .flick)
        layout.mirror(.flick)
        XCTAssertEqual(layout.rightColumn, [.cursorRight, .cursorLeft, .switchTab, .globe])
    }

    /// Return is not in the bottom row of a wide screen
    func testWideBottomRow() {
        var layout = FunctionKeyLayout()
        XCTAssertEqual(layout.wideBottomRow, [.switchTab, .globe, .space, .cursorLeft, .cursorRight, .dismiss])
        layout.swap(.switchTab, .globe, on: .qwerty)
        XCTAssertEqual(layout.wideBottomRow, [.globe, .switchTab, .space, .cursorLeft, .cursorRight, .dismiss])
        layout.reset(.qwerty)
        layout.mirror(.qwerty)
        XCTAssertEqual(layout.wideBottomRow, [.dismiss, .cursorLeft, .cursorRight, .space, .globe, .switchTab])
        // Moved on purpose: it stays there
        layout.reset(.qwerty)
        layout.swap(.switchTab, .dismiss, on: .qwerty)
        XCTAssertEqual(layout.wideBottomRow, [.dismiss, .globe, .switchTab, .space, .cursorLeft, .cursorRight])
    }

    func testHalvedBottomRow() {
        var layout = FunctionKeyLayout()
        XCTAssertEqual(layout.halvedBottomRow.left, [.switchTab, .globe, .space])
        XCTAssertEqual(layout.halvedBottomRow.right, [.space, .cursorLeft, .cursorRight, .dismiss])
        layout.mirror(.qwerty)
        XCTAssertEqual(layout.halvedBottomRow.left, [.dismiss, .cursorLeft, .cursorRight, .space])
        XCTAssertEqual(layout.halvedBottomRow.right, [.space, .globe, .switchTab])
        // The space key at the end of the row: the other keys are still shared between the halves
        layout.reset(.qwerty)
        layout.swap(.space, .switchTab, on: .qwerty)
        XCTAssertEqual(layout.halvedBottomRow.left.count, 3)
        XCTAssertEqual(layout.halvedBottomRow.right.count, 4)
    }

    func testGroupingArrows() {
        XCTAssertEqual(
            FunctionKeyLayout.groupingArrows([.space, .cursorLeft, .cursorRight, .enter]),
            [[.space], [.cursorLeft, .cursorRight], [.enter]]
        )
        XCTAssertEqual(
            FunctionKeyLayout.groupingArrows([.cursorLeft, .space, .cursorRight]), [[.cursorLeft], [.space], [.cursorRight]]
        )
    }

    /// The key that stops learning takes the place of another one, and gives it back
    func testLearningKey() {
        var layout = FunctionKeyLayout()
        XCTAssertNil(layout.replacedByLearning(on: .flick))
        layout.replaceByLearning(.cursorLeft, on: .flick)
        XCTAssertEqual(layout.leftColumn, [.dismiss, .learning, .switchTab, .globe])
        XCTAssertEqual(layout.replacedByLearning(on: .flick), .cursorLeft)
        XCTAssertNil(layout.replacedByLearning(on: .qwerty))
        XCTAssertEqual(FunctionKeyLayout(changes: layout.changes), layout)
        // Another key instead, after it was moved: the first one comes back where the learning key was
        layout.swap(.learning, .globe, on: .flick)
        layout.replaceByLearning(.dismiss, on: .flick)
        XCTAssertEqual(layout.leftColumn, [.learning, .globe, .switchTab, .cursorLeft])
        // Doing it twice returns to the same arrangement, also with one arrow
        layout.replaceByLearning(.cursorRight, on: .flick)
        let before = layout
        layout.mirror(.flick)
        layout.mirror(.flick)
        XCTAssertEqual(layout, before)
        layout.replaceByLearning(nil, on: .flick)
        XCTAssertFalse(layout[.flick].contains(.learning))
        XCTAssertEqual(Set(layout[.flick]), Set(FunctionKeyLayout.Board.flick.defaultKeys))
        // The keys the keyboard cannot do without stay
        layout.reset(.flick)
        layout.replaceByLearning(.globe, on: .flick)
        XCTAssertEqual(layout, FunctionKeyLayout())
    }

    /// Return is still not in the bottom row of a wide screen
    func testWideBottomRowWithTheLearningKey() {
        var layout = FunctionKeyLayout()
        layout.replaceByLearning(.dismiss, on: .qwerty)
        XCTAssertEqual(layout.wideBottomRow, [.switchTab, .globe, .learning, .space, .cursorLeft, .cursorRight])
    }

    /// Whatever is saved, every key stays on the keyboard
    func testInvalidArrangementsAreIgnored() {
        let changes = [
            "flick": ["dismiss", "left", "switch", "dismiss", "delete", "right", "space", "enter"],
            "qwerty": ["switch", "globe", "dismiss", "space", "left", "right"],
            "other": ["globe"],
        ]
        XCTAssertEqual(FunctionKeyLayout(changes: changes), FunctionKeyLayout())
        // The learning key instead of the globe
        XCTAssertEqual(
            FunctionKeyLayout(changes: ["qwerty": ["switch", "learning", "dismiss", "space", "left", "right", "enter"]]),
            FunctionKeyLayout()
        )
    }

    func testSaving() {
        var layout = FunctionKeyLayout()
        layout.mirror(.flick)
        KeyboardSettings.functionKeyLayout = layout
        XCTAssertNotNil(AppGroup.defaults.data(forKey: "keyboard.functionKeyLayout"))
        XCTAssertEqual(KeyboardSettings.functionKeyLayout, layout)
        KeyboardSettings.functionKeyLayout = FunctionKeyLayout()
        XCTAssertNil(AppGroup.defaults.object(forKey: "keyboard.functionKeyLayout"))
    }
}
