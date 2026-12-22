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

    /// Whatever is saved, every key stays on the keyboard
    func testInvalidArrangementsAreIgnored() {
        let changes = [
            "flick": ["dismiss", "left", "switch", "dismiss", "delete", "right", "space", "enter"],
            "qwerty": ["switch", "globe", "dismiss", "space", "left", "right"],
            "other": ["globe"],
        ]
        XCTAssertEqual(FunctionKeyLayout(changes: changes), FunctionKeyLayout())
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
