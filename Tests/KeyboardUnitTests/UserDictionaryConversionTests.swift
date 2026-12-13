import XCTest
@testable import KeyboardTestHost

/// Words from the user dictionaries (the app's own and the iOS one) come up as candidates when their reading is typed,
/// including readings with the long vowel mark "ー"
@MainActor
final class UserDictionaryConversionTests: KeyboardStateTestCase {
    override func tearDown() async throws {
        state.commitAsIs()
        UserDictionaryStore.save([])
        state.setSystemLexicon([])
        state.reloadSettings()
        try await super.tearDown()
    }

    private func assertCandidate(_ word: String, whenTyping reading: String, file: StaticString = #filePath, line: UInt = #line) {
        type(reading)
        XCTAssertTrue(
            state.candidates.contains { $0.text == word },
            "「\(reading)」で「\(word)」が候補に出ない: \(state.candidates.prefix(10).map(\.text))", file: file, line: line
        )
        state.commitAsIs()
    }

    func testAppWordWithLongVowelReading() {
        UserDictionaryStore.save([
            UserDictionaryEntry(word: "鯖鯖", reading: "さーばー"),
            UserDictionaryEntry(word: "金糸雀鍵", reading: "かなりーきー"),
        ])
        state.reloadSettings()
        assertCandidate("鯖鯖", whenTyping: "さーばー")
        assertCandidate("金糸雀鍵", whenTyping: "かなりーきー")
    }

    func testIOSWordWithLongVowelReading() {
        state.setSystemLexicon([(input: "さーばー", word: "鯖鯖"), (input: "かなりーきー", word: "金糸雀鍵")])
        // setSystemLexicon runs on the converter queue; reloadSettings waits for it there
        state.reloadSettings()
        assertCandidate("鯖鯖", whenTyping: "さーばー")
        assertCandidate("金糸雀鍵", whenTyping: "かなりーきー")
    }
}
