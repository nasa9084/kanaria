import XCTest
@testable import KeyboardTestHost

/// The test base. Restore the layout and emoji history changed by the previous test, then build the keyboard state
@MainActor
class KeyboardStateTestCase: XCTestCase {
    var state: KeyboardState!
    var proxy: FakeTextProxy!

    override func setUp() async throws {
        UserDefaults.standard.set("flick", forKey: "keyboard.layout")
        UserDefaults.standard.removeObject(forKey: "keyboard.recentEmoji")
        // Read candidates right after typing (BackgroundConversionTests covers the background path)
        KeyboardState.convertsInBackground = false
        state = KeyboardState()
        proxy = FakeTextProxy()
        state.proxyOverride = proxy
    }

    override func tearDown() async throws {
        state.commitAsIs()
        state = nil
        proxy = nil
        UserDefaults.standard.set("flick", forKey: "keyboard.layout")
    }

    func type(_ kana: String) {
        for character in kana {
            state.inputKana(String(character))
        }
    }
}
