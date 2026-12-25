import Conversion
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

    // The words are made up, so that neither the dictionary nor a compound of single kanji gives the same text

    func testVerbsAndAdjectivesAreInflected() {
        UserDictionaryStore.save([
            UserDictionaryEntry(word: "模猪る", reading: "もちょる", partOfSpeech: .godanVerb),
            UserDictionaryEntry(word: "模得る", reading: "もえる", partOfSpeech: .ichidanVerb),
            UserDictionaryEntry(word: "絵模い", reading: "えもい", partOfSpeech: .adjective),
        ])
        state.reloadSettings()
        for (reading, word) in [
            ("もちょる", "模猪る"), ("もちょった", "模猪った"), ("もちょらない", "模猪らない"), ("もちょれば", "模猪れば"), ("もちょろう", "模猪ろう"),
            ("もえない", "模得ない"), ("もえた", "模得た"), ("えもかった", "絵模かった"), ("えもくない", "絵模くない"),
        ] {
            assertCandidate(word, whenTyping: reading)
        }
        // The prediction is the dictionary form, not one that something must follow
        type("もちょ")
        XCTAssertTrue(state.candidates.contains { $0.text == "模猪る" }, "\(state.candidates.prefix(8).map(\.text))")
        XCTAssertFalse(state.candidates.contains { ["模猪っ", "模猪ら", "模猪りゃ"].contains($0.text) })
    }

    func testChangingOnlyThePartOfSpeechTakesEffect() {
        var entry = UserDictionaryEntry(word: "模猪る", reading: "もちょる")
        UserDictionaryStore.save([entry])
        state.reloadSettings()
        type("もちょった")
        XCTAssertFalse(state.candidates.contains { $0.text == "模猪った" })
        state.commitAsIs()
        entry.partOfSpeech = .godanVerb
        UserDictionaryStore.save([entry])
        state.reloadSettings()
        assertCandidate("模猪った", whenTyping: "もちょった")
    }

    func testShortcutComesUpOnlyForItsWholeReading() {
        UserDictionaryStore.save([UserDictionaryEntry(word: "夜露死苦", reading: "よろ", partOfSpeech: .shortcut)])
        state.reloadSettings()
        type("よろ")
        XCTAssertEqual(state.candidates.first?.text, "夜露死苦")
        state.commitAsIs()
        type("よろです")
        XCTAssertFalse(state.candidates.contains { $0.text.hasPrefix("夜露死苦") })
    }

    /// The app shows iOS's words, which only the keyboard gets
    func testIOSWordsAreSavedForTheAppWithFullAccess() {
        AppGroup.defaults.removeObject(forKey: SystemUserDictionaryStore.key)
        defer {
            state.hasFullAccessOverride = nil
            AppGroup.defaults.removeObject(forKey: SystemUserDictionaryStore.key)
        }
        let words = [(input: "さーばー", word: "鯖鯖"), (input: "Sapporo", word: "Sapporo")]
        state.hasFullAccessOverride = false
        state.setSystemLexicon(words)
        state.reloadSettings()
        XCTAssertNil(SystemUserDictionaryStore.load())
        state.hasFullAccessOverride = true
        state.setSystemLexicon(words)
        state.reloadSettings()
        XCTAssertEqual(SystemUserDictionaryStore.load()?.map(\.word), ["鯖鯖"])
    }
}
