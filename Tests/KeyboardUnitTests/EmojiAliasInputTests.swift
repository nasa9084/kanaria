import XCTest
@testable import KeyboardTestHost

/// Showing emoji with ":" and the user's own names
final class EmojiAliasInputTests: KeyboardStateTestCase {
    override func tearDown() async throws {
        EmojiAliasStore.save([])
        try await super.tearDown()
    }

    private func typeDirect(_ text: String) {
        for character in text {
            state.inputDirect(String(character))
        }
    }

    private func save(_ aliases: [(name: String, emoji: String)]) {
        EmojiAliasStore.save(aliases.map { EmojiAlias(name: $0.name, emoji: $0.emoji) })
        state.reloadSettings()
    }

    func testAliasShowsAndInsertsTheEmoji() {
        save([("tofu_on_fire", "📛")])
        proxy.reset(before: "ok ")
        typeDirect(":tofu")
        XCTAssertEqual(state.barItems, ["📛 tofu_on_fire"])
        state.tapBarItem(0)
        XCTAssertEqual(proxy.before, "ok 📛")
        XCTAssertTrue(state.barItems.isEmpty)
    }

    func testAliasComesBeforeTheNamesInTheTable() {
        typeDirect(":smile")
        XCTAssertNotEqual(state.barItems.first, "🍣 smile")
        typeDirect(":")
        save([("smile", "🍣")])
        typeDirect(":smile")
        XCTAssertEqual(state.barItems.first, "🍣 smile")
        XCTAssertTrue(state.barItems.contains { $0.hasPrefix("😄") }, "もとからある名前が出なくなった")
    }

    /// The emoji's own names still work, and it appears only once
    func testEmojiWithAnAliasAppearsOnce() {
        save([("thinking_hard", "🤔")])
        typeDirect(":thi")
        XCTAssertEqual(state.barItems.filter { $0.hasPrefix("🤔") }, ["🤔 thinking_hard"])
        typeDirect("nking_f")
        XCTAssertEqual(state.barItems.first, "🤔 thinking_face")
    }

    func testDeletedAliasIsGone() {
        save([("ryokai", "🫡")])
        save([])
        typeDirect(":ryokai")
        XCTAssertTrue(state.barItems.isEmpty)
    }
}
