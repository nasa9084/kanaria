import XCTest
@testable import KeyboardTestHost

/// Temporary experiment (not merged): does an unrelated first candidate appear after earlier input?
final class StaleCandidateExperimentTests: KeyboardStateTestCase {
    private func show(_ label: String) {
        print("EXP \(label): \(state.candidates.prefix(5).map(\.text).joined(separator: " / "))")
    }

    private func run(zenzai: Bool) {
        KeyboardSettings.zenzaiEnabled = zenzai
        state.reloadSettings()
        print("EXP ==== zenzai \(zenzai)")
        // 1. Commit as typed, then type something else
        type("できたっぽい")
        show("1a できたっぽい")
        state.enter()
        type("どういう")
        show("1b どういう (after enter)")
        state.enter()
        // 2. Convert with a candidate, then type something else
        type("それだと")
        show("2a それだと")
        state.tapCandidate(0)
        type("へんな")
        show("2b へんな (after tapping 0)")
        state.enter()
        // 3. Choose a candidate that covers only part of the text, then keep typing
        type("じかんがたったからどういう")
        show("3a full")
        if let index = state.candidates.firstIndex(where: { $0.text == "時間が" || $0.text == "時間" }) {
            state.tapCandidate(index)
            show("3b rest after choosing \(index)")
        }
        type("こと")
        show("3c + こと")
        state.enter()
        // 4. Space-select then commit, then type
        type("ありかとう")
        state.space()
        state.enter()
        type("へんな")
        show("4 へんな (after space+enter)")
        state.enter()
        KeyboardSettings.zenzaiEnabled = false
    }

    func testOff() { run(zenzai: false) }

    func testOn() throws {
        try XCTSkipIf(KanaKanjiEngine.zenzaiModelURL == nil)
        executionTimeAllowance = 600
        run(zenzai: true)
    }
}
