import Romaji
import Testing

@testable import Composition

/// Knows a few words, each a phrase, and leaves the rest in kana
private final class FakeConverter: PhraseConverter {
    var words = [
        "きょうは": ["今日は", "京は"], "いいてんき": ["いい天気"], "きょう": ["今日", "京"], "はいい": ["灰い"], "てんき": ["天気", "転記"],
        "ありがとう": ["有難う"],
    ]
    var learned: [String] = []
    var contexts: [String] = []

    func phrases(for reading: String, after context: String) -> [ConvertedPhrase] {
        contexts.append(context)
        var phrases: [ConvertedPhrase] = []
        var rest = Substring(reading)
        while !rest.isEmpty {
            let length = (1...rest.count).last { words[String(rest.prefix($0))] != nil } ?? rest.count
            let part = String(rest.prefix(length))
            phrases.append(ConvertedPhrase(text: words[part]?[0] ?? part, reading: part))
            rest = rest.dropFirst(length)
        }
        return phrases
    }

    func candidates(for reading: String, after context: String) -> [String] { words[reading] ?? [] }

    func suggestions(for reading: String, after context: String) -> [ConvertedPhrase] {
        words.keys.sorted().filter { $0.hasPrefix(reading) && $0 != reading }.map { ConvertedPhrase(text: words[$0]![0], reading: $0) }
    }

    func learn(_ phrase: ConvertedPhrase, after context: String) { learned.append("\(context)|\(phrase.text)") }
}

struct ComposerTests {
    private let converter = FakeConverter()
    private let composer: Composer

    init() {
        composer = Composer(converter: converter)
        composer.settings.predicts = false
    }

    /// Returns what went into the document
    @discardableResult
    private func type(_ text: String) -> String {
        text.map { composer.handle($0 == " " ? .space : .character($0)).committed }.joined()
    }

    /// The marked text, with the phrases apart and the one in focus in brackets
    private var shown: String {
        composer.marked.parts.map { $0.style == .focusedPhrase ? "[\($0.text)]" : $0.text }.joined(separator: "/")
    }

    // MARK: - Typing

    @Test(arguments: [
        ("konnnitiha", "こんにちは"), ("kyouhaiitenki", "きょうはいいてんき"), ("gakkou", "がっこう"), ("matcha", "まっちゃ"),
        ("hon", "ほn"), ("honwo", "ほんを"), ("kin'enn", "きんえん"), ("fairu", "ふぁいる"), ("dhisuku", "でぃすく"),
        ("xtu", "っ"), ("wwww", "っっっw"), ("ra-men", "らーめn"), ("a,b.", "あ、b。"), ("3.14", "3.14"), ("3.", "3。"), ("1-2", "1-2"),
        ("zh", "←"), ("(a)", "（あ）"), ("[a]!", "「あ」！"), ("Swift", "Swift"), ("kakuSwift3", "かくSwift3"), ("kq", "kq"),
    ])
    func makesKana(typed: String, kana: String) {
        type(typed)
        #expect(composer.marked.text == kana)
    }

    @Test func everyKanaCanBeTyped() {
        for kana in "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをんがぎぐげござじずぜぞだぢづでどばびぶべぼぱぴぷぺぽぁぃぅぇぉっゃゅょゎゔー" {
            let letters = RomajiTable.letters(for: kana)
            composer.discard()
            type(letters)
            #expect(composer.marked.text == String(kana), "\(letters)")
        }
    }

    @Test func enterCommitsTheKana() {
        type("hon")
        #expect(composer.handle(.enter) == .init(isHandled: true, committed: "ほん"))
        #expect(!composer.isComposing)
        #expect(composer.marked.isEmpty)
        #expect(converter.learned.isEmpty)
        // Now it is for the application
        #expect(composer.handle(.enter) == .ignored)
        #expect(composer.handle(.left) == .ignored)
    }

    @Test func editsInTheMiddle() {
        type("syaka")
        _ = composer.handle(.left)
        _ = composer.handle(.left)
        #expect(composer.marked.cursor == 1)
        type("n")
        #expect(composer.marked.text == "しnゃか")
        _ = composer.handle(.backspace)
        _ = composer.handle(.delete)
        #expect(composer.marked.text == "しか")
        _ = composer.handle(.end)
        _ = composer.handle(.backspace)
        _ = composer.handle(.backspace)
        #expect(!composer.isComposing)
    }

    @Test func deletesOneKanaOfTwo() {
        type("kya")
        _ = composer.handle(.backspace)
        #expect(composer.marked.text == "き")
        #expect(composer.handle(.escape).isHandled)
        #expect(!composer.isComposing)
    }

    @Test func theKanaKeyEndsLetters() {
        type("Swift")
        _ = composer.handle(.kana)
        type("de")
        #expect(composer.marked.text == "Swiftで")
    }

    @Test func followsTheSettings() {
        composer.settings.comma = .fullWidth
        composer.settings.period = .fullWidth
        composer.settings.usesFullWidthDigits = true
        composer.settings.usesFullWidthSymbols = false
        type("a,i.1!")
        #expect(composer.marked.text == "あ，い．１!")
        composer.discard()
        #expect(composer.handle(.space).committed == "　")
        #expect(composer.handle(.space, shift: true).committed == " ")
        composer.settings.usesFullWidthSpace = false
        #expect(composer.handle(.space) == .ignored)
        #expect(composer.handle(.space, shift: true).committed == "　")
    }

    // MARK: - Converting

    @Test func convertsPhraseByPhrase() {
        type("kyouhaiitenki ")
        #expect(shown == "[今日は]/いい天気")
        #expect(composer.candidates == nil)
        type(" ")
        #expect(shown == "[京は]/いい天気")
        #expect(composer.candidates?.texts == ["今日は", "京は", "きょうは", "キョウハ", "ｷｮｳﾊ"])
        #expect(composer.candidates?.selected == 1)
        _ = composer.handle(.right)
        #expect(shown == "京は/[いい天気]")
        #expect(composer.candidates == nil)
        _ = composer.handle(.down)
        #expect(composer.candidates?.position == 2)
        #expect(composer.handle(.enter).committed == "京はいいてんき")
        #expect(converter.learned == ["|京は", "京は|いいてんき"])
    }

    @Test func goesAroundTheCandidates() {
        type("tenki  ")
        #expect(shown == "[転記]")
        _ = composer.handle(.up)
        #expect(shown == "[天気]")
        _ = composer.handle(.space, shift: true)
        #expect(shown == "[ﾃﾝｷ]")
        type(" ")
        #expect(shown == "[天気]")
    }

    @Test func choosesByNumber() {
        type("kyouhatenki  1")
        #expect(shown == "今日は/[天気]")
        type(" ")
        // There is no ninth
        #expect(type("9") == "")
        #expect(type("2") == "")
        #expect(shown == "今日は/[転記]")
        // Not shown any more, so this is a digit
        #expect(type("2") == "今日は転記")
        #expect(composer.marked.text == "2")
    }

    @Test func changesWhereAPhraseEnds() {
        type("kyouhaiitenki ")
        _ = composer.handle(.left, shift: true)
        #expect(shown == "[今日]/灰い/天気")
        _ = composer.handle(.right, shift: true)
        #expect(shown == "[今日は]/いい天気")
        for _ in 0..<20 { _ = composer.handle(.right, shift: true) }
        #expect(shown == "[きょうはいいてんき]")
        for _ in 0..<20 { _ = composer.handle(.left, shift: true) }
        #expect(composer.marked.parts.first?.text == "き")
        #expect(composer.handle(.enter).committed.first == "き")
    }

    @Test func goesBackToTyping() {
        type("tenki ")
        _ = composer.handle(.backspace)
        #expect(shown == "てんき")
        type("ga")
        #expect(shown == "てんきが")
    }

    @Test func typingCommitsTheConversion() {
        #expect(type("kyouha tenki") == "今日は")
        #expect(shown == "てんき")
        type(" ")
        // The document does not have it yet when this is typed
        #expect(converter.contexts.last == "今日は")
    }

    @Test func readsTheDocumentOnlyWhenTypingStarts() {
        var asked = 0
        for character in "tenki" {
            _ = composer.handle(.character(character)) {
                asked += 1
                return "明日の"
            }
        }
        type(" ")
        #expect(asked == 1)
        #expect(converter.contexts.last == "明日の")
        _ = composer.handle(.enter)
        #expect(converter.learned == ["明日の|天気"])
    }

    @Test func doesNotLearnWhenTurnedOff() {
        composer.settings.learns = false
        type("tenki ")
        #expect(composer.handle(.enter).committed == "天気")
        #expect(converter.learned.isEmpty)
    }

    // MARK: - Other forms

    @Test func writesInOtherForms() {
        type("gakkou")
        for (form, text) in [
            (Key.Form.katakana, "ガッコウ"), (.halfWidthKatakana, "ｶﾞｯｺｳ"), (.halfWidthLetters, "gakkou"), (.halfWidthLetters, "GAKKOU"),
            (.halfWidthLetters, "Gakkou"), (.halfWidthLetters, "gakkou"), (.fullWidthLetters, "ｇａｋｋｏｕ"), (.hiragana, "がっこう"),
        ] {
            _ = composer.handle(.convert(to: form))
            #expect(composer.marked.text == text)
        }
    }

    @Test func writesOnePhraseInLetters() {
        type("kyouhatenki ")
        _ = composer.handle(.right)
        _ = composer.handle(.convert(to: .halfWidthLetters))
        #expect(shown == "今日は/[tenki]")
        #expect(composer.handle(.enter).committed == "今日はtenki")
        #expect(converter.learned == ["|今日は"])
    }

    // MARK: - While typing

    @Test func offersWhatMayComeNext() {
        composer.settings.predicts = true
        type("ari")
        #expect(shown == "あり")
        #expect(composer.candidates == .init(texts: ["有難う"], selected: nil, position: 0))
        _ = composer.handle(.tab)
        #expect(shown == "[有難う]")
        _ = composer.handle(.up)
        #expect(shown == "あり")
        _ = composer.handle(.down)
        #expect(type("g") == "有難う")
        #expect(converter.learned == ["|有難う"])
        #expect(shown == "g")
    }

    @Test func choosesASuggestionWithTheMouse() {
        composer.settings.predicts = true
        type("ari")
        #expect(composer.chooseCandidate(at: 0).committed == "有難う")
        #expect(composer.chooseCandidate(at: 0) == .ignored)
    }

    @Test func digitsAreTypedUnlessASuggestionIsChosen() {
        composer.settings.predicts = true
        type("ari1")
        #expect(shown == "あり1")
    }

    @Test func convertsWhileTyping() {
        composer.settings.convertsWhileTyping = true
        type("kyouhatenk")
        #expect(shown == "今日はてんk")
        type("i")
        #expect(shown == "今日は天気")
        // The kana come back to be edited
        _ = composer.handle(.left)
        #expect(shown == "きょうはてんき")
        _ = composer.handle(.end)
        #expect(composer.handle(.enter).committed == "今日は天気")
    }
}
