import XCTest
@testable import KeyboardTestHost

/// Where iOS shows no globe of its own, the globe key goes flick → QWERTY → the next keyboard (App Review 4.4.1)
@MainActor
final class NextKeyboardTests: XCTestCase {
    private var state: KeyboardState!
    private var advanced = 0

    override func setUp() async throws {
        KeyboardState.convertsInBackground = false
        UserDefaults.standard.set("flick", forKey: "keyboard.layout")
        state = KeyboardState()
        state.proxyOverride = FakeTextProxy()
        advanced = 0
        state.advanceToNextInputModeOverride = { [unowned self] in advanced += 1 }
    }

    override func tearDown() async throws {
        KeyboardSettings.layouts = .both
        UserDefaults.standard.set("flick", forKey: "keyboard.layout")
    }

    func testWithoutIOSGlobeTheThirdPressMovesToTheNextKeyboard() {
        state.needsGlobeKey = true
        state.toggleLayout()
        XCTAssertEqual(state.layout, .qwerty)
        XCTAssertEqual(advanced, 0)
        state.toggleLayout()
        XCTAssertEqual(advanced, 1)
        // Coming back, Kanaria starts in flick
        XCTAssertEqual(state.layout, .flick)
        XCTAssertEqual(state.tab, .kana)
        XCTAssertEqual(UserDefaults.standard.string(forKey: "keyboard.layout"), "flick")
    }

    /// With one layout there is nothing to toggle, whether or not iOS shows its own globe
    func testWithOneLayoutTheKeyAlwaysMovesToTheNextKeyboard() {
        for (layouts, layout) in [(KeyboardSettings.Layouts.flick, KeyboardState.Layout.flick), (.qwerty, .qwerty)] {
            KeyboardSettings.layouts = layouts
            state.reloadSettings()
            XCTAssertEqual(state.layout, layout)
            XCTAssertEqual(state.tab, layout == .flick ? .kana : .english)
            for needsGlobeKey in [true, false] {
                state.needsGlobeKey = needsGlobeKey
                advanced = 0
                state.toggleLayout()
                XCTAssertEqual(advanced, 1)
                XCTAssertEqual(state.layout, layout)
            }
        }
        // Even if the other one was used last
        XCTAssertEqual(KeyboardState().layout, .qwerty)
    }

    func testOnlyFlickInAnASCIIField() {
        KeyboardSettings.layouts = .flick
        state.reloadSettings()
        state.prepare(for: .URL)
        XCTAssertEqual(state.layout, .flick)
        XCTAssertEqual(state.tab, .english)
        state.prepare(for: .default)
        XCTAssertEqual(state.tab, .kana)
    }

    func testWithIOSGlobeTheKeyOnlyTogglesTheLayouts() {
        state.needsGlobeKey = false
        state.toggleLayout()
        state.toggleLayout()
        XCTAssertEqual(state.layout, .flick)
        XCTAssertEqual(advanced, 0)
    }
}
