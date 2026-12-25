import Composition
import Conversion
import Foundation
import Testing

@testable import SyrinxConversion

/// With the real dictionary (scripts/fetch-dictionary.sh)
private let dictionaryURL = URL(filePath: #filePath).deletingLastPathComponent()
    .appending(path: "../../../Vendor/Syrinx/mozc.syrinxdict").standardizedFileURL

@Suite(.enabled(if: FileManager.default.fileExists(atPath: dictionaryURL.path)))
struct SyrinxConverterTests {
    private func composer(_ converter: SyrinxConverter) -> Composer { Composer(converter: converter) }

    private func type(_ text: String, in composer: Composer) -> String {
        text.map { composer.handle($0 == " " ? .space : $0 == "\n" ? .enter : .character($0)).committed }.joined()
    }

    @Test func typesASentence() throws {
        let composer = composer(try SyrinxConverter(dictionaryURL: dictionaryURL))
        #expect(type("kyouhaiitenkidesune. \n", in: composer) == "今日はいい天気ですね。")
        #expect(type("Swiftdekaku \n", in: composer) == "Swiftdekaku")
        #expect(type("nihonngonyuuryokuwotukuru \n", in: composer) == "日本語入力を作る")
    }

    @Test func everyReadingIsKeptWhole() throws {
        let converter = try SyrinxConverter(dictionaryURL: dictionaryURL)
        for reading in ["わたしはきのうともだちにあいました", "ー", "abcをかく", "、。", "ゔぁいおりん", "3じに", "ん"] {
            #expect(converter.phrases(for: reading, after: "").map(\.reading).joined() == reading)
        }
    }

    @Test func offersWordsThatGoOn() throws {
        let converter = try SyrinxConverter(dictionaryURL: dictionaryURL)
        #expect(converter.suggestions(for: "ありが", after: "").contains { $0.reading == "ありがとう" })
    }

    @Test func usesRegisteredWords() throws {
        let converter = try SyrinxConverter(dictionaryURL: dictionaryURL)
        converter.setUserDictionary([UserDictionaryEntry(word: "Kanaria", reading: "カナリア")])
        #expect(converter.candidates(for: "かなりあ", after: "").contains("Kanaria"))
    }

    @Test func keepsWhatWasLearned() throws {
        let historyURL = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).appending(path: "history.json")
        defer { try? FileManager.default.removeItem(at: historyURL.deletingLastPathComponent()) }
        let first = try SyrinxConverter(dictionaryURL: dictionaryURL, historyURL: historyURL)
        let other = try #require(first.candidates(for: "はし", after: "").dropFirst().first)
        first.learn(ConvertedPhrase(text: other, reading: "はし"), after: "")
        first.finishSaving()

        let second = try SyrinxConverter(dictionaryURL: dictionaryURL, historyURL: historyURL)
        #expect(second.phrases(for: "はし", after: "") == [ConvertedPhrase(text: other, reading: "はし")])
        second.resetLearning()
        #expect(!FileManager.default.fileExists(atPath: historyURL.path))
        #expect(second.candidates(for: "はし", after: "").first != other)
    }
}
