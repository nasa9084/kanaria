import UIKit
import XCTest
@testable import KeyboardTestHost

/// Opening in QWERTY for URL, email and other ASCII fields, and on the number tab for digit fields
@MainActor
final class FieldKindTests: XCTestCase {
    private var state: KeyboardState!

    override func setUp() async throws {
        KeyboardState.convertsInBackground = false
        UserDefaults.standard.set("flick", forKey: "keyboard.layout")
        state = KeyboardState()
        state.proxyOverride = FakeTextProxy()
    }

    override func tearDown() async throws {
        UserDefaults.standard.set("flick", forKey: "keyboard.layout")
    }

    func testFieldKinds() {
        XCTAssertEqual(KeyboardState.fieldKind(for: .URL), .ascii)
        XCTAssertEqual(KeyboardState.fieldKind(for: .emailAddress), .ascii)
        XCTAssertEqual(KeyboardState.fieldKind(for: .asciiCapable), .ascii)
        XCTAssertEqual(KeyboardState.fieldKind(for: .numberPad), .number)
        XCTAssertEqual(KeyboardState.fieldKind(for: .default), .any)
        XCTAssertEqual(KeyboardState.fieldKind(for: .webSearch), .any)
    }

    func testURLFieldOpensInQwertyWithoutChangingTheSavedLayout() {
        state.prepare(for: .URL)
        XCTAssertEqual(state.layout, .qwerty)
        XCTAssertEqual(state.tab, .english)
        XCTAssertEqual(UserDefaults.standard.string(forKey: "keyboard.layout"), "flick")

        // Back in an ordinary field: the layout the user chose
        state.prepare(for: .default)
        XCTAssertEqual(state.layout, .flick)
        XCTAssertEqual(state.tab, .kana)
    }

    func testOrdinaryFieldFirstLeavesTheKeyboardAsItIs() {
        state.switchTab()
        state.prepare(for: .default)
        XCTAssertEqual(state.tab, .english)
    }

    func testNumberFieldOpensTheNumberTab() {
        state.prepare(for: .numberPad)
        XCTAssertEqual(state.layout, .flick)
        XCTAssertEqual(state.tab, .number)
    }

    func testSameKindAgainKeepsTheUsersSwitch() {
        state.prepare(for: .emailAddress)
        state.toggleLayout()
        // Typing in the same field calls prepare again; it must not undo the switch
        state.prepare(for: .emailAddress)
        XCTAssertEqual(state.layout, .flick)
    }
}
