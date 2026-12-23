import XCTest
@testable import AppTestHost

/// The user's own names for emoji: how they are validated, and carrying them over in the backup file
final class EmojiAliasTests: XCTestCase {
    override func tearDown() {
        EmojiAliasStore.save([])
        SnippetStore.save([])
        UserDictionaryStore.save([])
    }

    private func error(_ name: String, _ emoji: String, existing: [EmojiAlias] = [], editingID: UUID? = nil) -> EmojiAliases.ValidationError? {
        if case .failure(let error) = EmojiAliases.validate(name: name, emoji: emoji, existing: existing, editingID: editingID) {
            return error
        }
        return nil
    }

    func testNameIsNormalized() throws {
        for name in ["ok", " OK ", ":ok:", ":ok", "ｏｋ", "：ＯＫ："] {
            XCTAssertEqual(try EmojiAliases.validate(name: name, emoji: "👌", existing: []).get().name, "ok", name)
        }
        XCTAssertEqual(try EmojiAliases.validate(name: "+1_a-b", emoji: " 👍 ", existing: []).get().emoji, "👍")
    }

    func testNamesThatCannotBeTypedAreRejected() {
        XCTAssertEqual(error("o", "👌"), .nameTooShort)
        XCTAssertEqual(error("::", "👌"), .nameTooShort)
        XCTAssertEqual(error("おけ", "👌"), .nameCharacters)
        XCTAssertEqual(error("o k", "👌"), .nameCharacters)
        XCTAssertEqual(error("a:b", "👌"), .nameCharacters)
        XCTAssertEqual(error("100ten", "💯"), .nameStartsWithDigit)
        XCTAssertNil(error(String(repeating: "a", count: EmojiAliases.maxNameLength), "👌"))
        XCTAssertEqual(error(String(repeating: "a", count: EmojiAliases.maxNameLength + 1), "👌"), .nameTooLong)
    }

    func testOnlyOneEmojiIsAccepted() {
        for emoji in ["👌", "👌🏽", "☝🏽", "❤️", "❤️‍🔥", "👨‍👩‍👧", "🇯🇵", "1️⃣", "🏴󠁧󠁢󠁥󠁮󠁧󠁿"] {
            XCTAssertNil(error("name", emoji), emoji)
        }
        for text in ["", "a", "1", "#", "©", "あ", "👌👌", "👌a", ":ok:"] {
            XCTAssertEqual(error("name", text), .notOneEmoji, text)
        }
    }

    func testDuplicatesAndLimit() {
        let ok = EmojiAlias(name: "ok", emoji: "👌")
        XCTAssertEqual(error("OK", "👌", existing: [ok]), .duplicate)
        XCTAssertNil(error("ok", "👌", existing: [ok], editingID: ok.id))
        // One name for several emoji and several names for one emoji are both fine
        XCTAssertNil(error("ok", "🆗", existing: [ok]))
        XCTAssertNil(error("okay", "👌", existing: [ok]))
        let full = (0..<EmojiAliases.maxCount).map { EmojiAlias(name: "name\($0)", emoji: "👌") }
        XCTAssertEqual(error("ok", "👌", existing: full), .tooMany)
        XCTAssertNil(error("ok", "👌", existing: full, editingID: full[0].id))
    }

    func testAliasesAreCarriedOverInTheFile() throws {
        XCTAssertNil(try KeyboardBackup.decode(KeyboardBackup.current().fileData()).emojiAliases)
        EmojiAliasStore.save([EmojiAlias(name: "ok", emoji: "👌"), EmojiAlias(name: "love", emoji: "❤️")])
        let read = try KeyboardBackup.decode(KeyboardBackup.current().fileData())
        // Only what is not there yet is added, and what is there stays
        let mine = EmojiAlias(name: "ok", emoji: "👌")
        let other = EmojiAlias(name: "ok", emoji: "🆗")
        EmojiAliasStore.save([mine, other])
        XCTAssertEqual(read.newEmojiAliasCount(existing: EmojiAliasStore.load()), 1)
        read.apply()
        let loaded = EmojiAliasStore.load()
        XCTAssertEqual(loaded.map(\.name), ["ok", "ok", "love"])
        XCTAssertEqual(loaded.map(\.emoji), ["👌", "🆗", "❤️"])
        XCTAssertEqual(Array(loaded.prefix(2)), [mine, other])
        read.apply()
        XCTAssertEqual(EmojiAliasStore.load(), loaded)
    }

    func testAnOlderFileKeepsTheAliases() throws {
        let old = try KeyboardBackup.current().fileData()
        let aliases = [EmojiAlias(name: "ok", emoji: "👌")]
        EmojiAliasStore.save(aliases)
        try KeyboardBackup.decode(old).apply()
        XCTAssertEqual(EmojiAliasStore.load(), aliases)
    }

    func testInvalidAliasesInTheFileAreNotAdded() throws {
        var backup = KeyboardBackup.current()
        backup.emojiAliases = [.init(name: "おけ", emoji: "👌"), .init(name: "ok", emoji: "text"), .init(name: "OK", emoji: "👌")]
        try KeyboardBackup.decode(backup.fileData()).apply()
        XCTAssertEqual(EmojiAliasStore.load().map(\.name), ["ok"])
        backup.emojiAliases = Array(repeating: .init(name: "ok", emoji: "👌"), count: EmojiAliases.maxCount + 1)
        XCTAssertThrowsError(try KeyboardBackup.decode(backup.fileData()))
    }
}
