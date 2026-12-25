/// Turns key presses into text: what is typed, how it is converted, and what goes into the document.
///
/// Give it each key, then put what it returns into the document and show `marked` and `candidates`. Not thread-safe.
public final class Composer {
    public struct Result: Equatable, Sendable {
        /// Whether the key did something here. If not, it is for the application
        public var isHandled: Bool
        /// The text to put into the document, before showing what is marked now
        public var committed: String

        static let ignored = Result(isHandled: false, committed: "")
        static let handled = Result(isHandled: true, committed: "")
    }

    /// Text that is not in the document yet
    public struct Marked: Equatable, Sendable {
        public enum Style: Sendable {
            case typing, phrase, focusedPhrase
        }

        public struct Part: Equatable, Sendable {
            public var text: String
            public var style: Style
        }

        public var parts: [Part] = []
        /// In characters, from the start of the text
        public var cursor = 0

        public var text: String { parts.map(\.text).joined() }
        public var isEmpty: Bool { parts.isEmpty }
    }

    public struct Candidates: Equatable, Sendable {
        public var texts: [String]
        /// nil when these are suggestions and none is chosen yet
        public var selected: Int?
        /// Where the text they are for begins in the marked text, in characters
        public var position: Int
        /// The candidates shown together
        public static let pageSize = 9

        public init(texts: [String], selected: Int?, position: Int) {
            self.texts = texts
            self.selected = selected
            self.position = position
        }

        public var page: Range<Int> {
            let start = (selected ?? 0) / Self.pageSize * Self.pageSize
            return start..<min(start + Self.pageSize, texts.count)
        }
    }

    /// A phrase being converted
    private struct Segment {
        var phrase: ConvertedPhrase
        /// Looked up when first needed
        var candidates: [String]?
        /// Whether the text is one to learn, not only another form of the letters
        var isLearnable = true
    }

    private enum State {
        case typing
        case converting(segments: [Segment], focus: Int, showsCandidates: Bool)
    }

    public var settings: CompositionSettings
    private let converter: any PhraseConverter
    private var buffer = RomajiBuffer()
    private var state = State.typing
    private var suggestions: [ConvertedPhrase] = []
    private var selectedSuggestion: Int?
    /// The text before what is being typed
    private var context = ""

    public init(converter: any PhraseConverter, settings: CompositionSettings = CompositionSettings()) {
        self.converter = converter
        self.settings = settings
    }

    public var isComposing: Bool { !buffer.isEmpty }

    // MARK: - Keys

    /// - Parameter precedingText: gives the text before the cursor in the document. Asked for only when typing starts
    public func handle(_ key: Key, shift: Bool = false, precedingText: () -> String = { "" }) -> Result {
        guard isComposing else { return start(with: key, shift: shift, precedingText: precedingText) }
        if case .converting(let segments, let focus, let showsCandidates) = state {
            return handle(key, shift: shift, segments: segments, focus: focus, showsCandidates: showsCandidates)
        }
        return selectedSuggestion == nil ? handleTyping(key, shift: shift) : handleSuggestion(key, shift: shift)
    }

    /// Choose one of the candidates shown (by its number or with the mouse)
    public func chooseCandidate(at index: Int) -> Result {
        guard isComposing else { return .ignored }
        guard case .converting(var segments, let focus, _) = state else {
            guard suggestions.indices.contains(index) else { return .ignored }
            selectedSuggestion = index
            return commit()
        }
        guard let texts = segments[focus].candidates, texts.indices.contains(index) else { return .ignored }
        choose(texts[index], for: &segments[focus])
        state = .converting(segments: segments, focus: min(focus + 1, segments.count - 1), showsCandidates: false)
        return .handled
    }

    /// Put what is being typed into the document as it is shown now
    public func commit() -> Result {
        guard isComposing else { return .ignored }
        buffer.finishPending()
        var phrases: [ConvertedPhrase] = []
        var learned: [Bool] = []
        switch state {
        case .converting(let segments, _, _):
            phrases = segments.map(\.phrase)
            learned = segments.map(\.isLearnable)
        case .typing:
            if let selectedSuggestion {
                phrases = [suggestions[selectedSuggestion]]
                learned = [true]
            } else if let live = livePhrases() {
                phrases = live
                learned = live.map { _ in true }
            } else {
                phrases = [ConvertedPhrase(text: buffer.text, reading: buffer.text)]
                learned = [false]
            }
        }
        var before = context
        for (phrase, isLearned) in zip(phrases, learned) {
            if settings.learns, isLearned { converter.learn(phrase, after: before) }
            before += phrase.text
        }
        discard()
        // For what is typed next, before the document has the text
        context = before
        return Result(isHandled: true, committed: phrases.map(\.text).joined())
    }

    /// Forget what is being typed
    public func discard() {
        buffer = RomajiBuffer()
        state = .typing
        clearSuggestions()
    }

    private func start(with key: Key, shift: Bool, precedingText: () -> String) -> Result {
        switch key {
        case .character(let character):
            context = precedingText()
            insert(character)
            return .handled
        case .space where settings.usesFullWidthSpace != shift:
            return Result(isHandled: true, committed: "\u{3000}")
        case .space where shift:
            return Result(isHandled: true, committed: " ")
        default:
            return .ignored
        }
    }

    private func insert(_ character: Character) {
        buffer.insert(character, settings: settings)
        updateSuggestions()
    }

    /// Commit, then type a character
    private func commit(thenType character: Character) -> Result {
        let result = commit()
        insert(character)
        return result
    }

    private func handleTyping(_ key: Key, shift: Bool) -> Result {
        switch key {
        case .character(let character):
            insert(character)
            return .handled
        case .space:
            convert()
            return .handled
        case .enter:
            return commit()
        case .escape:
            discard()
            return .handled
        case .convert(let form):
            convertAll(to: form)
            return .handled
        case .tab, .down:
            if !suggestions.isEmpty { selectedSuggestion = 0 }
            return .handled
        case .kana:
            buffer.finishPending()
            buffer.endLatin()
        case .backspace: buffer.deleteBackward()
        case .delete: buffer.deleteForward()
        case .left: buffer.moveLeft()
        case .right: buffer.moveRight()
        case .home: buffer.moveToStart()
        case .end: buffer.moveToEnd()
        case .up, .pageUp, .pageDown, .eisu: break
        }
        updateSuggestions()
        return .handled
    }

    private func handleSuggestion(_ key: Key, shift: Bool) -> Result {
        guard let selected = selectedSuggestion else { return .ignored }
        let count = suggestions.count
        switch key {
        case .character(let character):
            if let number = character.wholeNumberValue, (1...count).contains(number) { return chooseCandidate(at: number - 1) }
            return commit(thenType: character)
        case .enter:
            return commit()
        case .tab where shift, .space where shift, .up:
            // Before the first one is what was typed
            selectedSuggestion = selected > 0 ? selected - 1 : nil
        case .tab, .space, .down:
            selectedSuggestion = (selected + 1) % count
        case .escape, .backspace:
            selectedSuggestion = nil
        case .convert(let form):
            convertAll(to: form)
        default:
            break
        }
        return .handled
    }

    private func handle(_ key: Key, shift: Bool, segments: [Segment], focus: Int, showsCandidates: Bool) -> Result {
        var segments = segments
        var focus = focus
        var showsCandidates = showsCandidates
        switch key {
        case .character(let character):
            if showsCandidates, let number = character.wholeNumberValue, number > 0, let candidates {
                let index = candidates.page.lowerBound + number - 1
                return candidates.page.contains(index) ? chooseCandidate(at: index) : .handled
            }
            return commit(thenType: character)
        case .enter:
            return commit()
        case .escape, .backspace:
            state = .typing
            buffer.moveToEnd()
            updateSuggestions()
            return .handled
        case .space, .tab, .down, .up:
            let isBackward = key == .up || (shift && key != .down)
            // The candidates are not shown for the first conversion, only from the next one on
            lookUpCandidates(for: &segments, at: focus)
            move(by: isBackward ? -1 : 1, in: &segments[focus])
            showsCandidates = true
        case .pageDown, .pageUp:
            if showsCandidates { movePage(by: key == .pageUp ? -1 : 1, in: &segments[focus]) }
        case .left, .right:
            showsCandidates = false
            if shift {
                resize(&segments, at: focus, by: key == .left ? -1 : 1)
            } else {
                focus = min(max(focus + (key == .left ? -1 : 1), 0), segments.count - 1)
            }
        case .home, .end:
            showsCandidates = false
            focus = key == .home ? 0 : segments.count - 1
        case .convert(let form):
            showsCandidates = false
            let start = segments[..<focus].reduce(0) { $0 + $1.phrase.reading.count }
            write(&segments[focus], in: form, typed: buffer.typed(in: start..<(start + segments[focus].phrase.reading.count)))
        case .delete, .kana, .eisu:
            break
        }
        state = .converting(segments: segments, focus: focus, showsCandidates: showsCandidates)
        return .handled
    }

    // MARK: - Converting

    private func convert() {
        buffer.finishPending()
        let phrases = converter.phrases(for: buffer.text, after: context)
        guard !phrases.isEmpty else { return }
        clearSuggestions()
        state = .converting(segments: phrases.map { Segment(phrase: $0) }, focus: 0, showsCandidates: false)
    }

    private func convertAll(to form: Key.Form) {
        buffer.finishPending()
        clearSuggestions()
        var segment = Segment(phrase: ConvertedPhrase(text: buffer.text, reading: buffer.text))
        write(&segment, in: form, typed: buffer.typed(in: 0..<buffer.text.count))
        state = .converting(segments: [segment], focus: 0, showsCandidates: false)
    }

    private func write(_ segment: inout Segment, in form: Key.Form, typed: String) {
        let reading = segment.phrase.reading
        switch form {
        case .hiragana: segment.phrase.text = reading
        case .katakana: segment.phrase.text = CharacterForms.katakana(reading)
        case .halfWidthKatakana: segment.phrase.text = CharacterForms.halfWidthKatakana(reading)
        case .halfWidthLetters, .fullWidthLetters:
            // As typed, then in capitals, then with only the first one capital
            let typed = CharacterForms.halfWidth(typed)
            let forms = [typed, typed.uppercased(), typed.prefix(1).uppercased() + typed.dropFirst().lowercased(), typed.lowercased()]
                .map { form == .fullWidthLetters ? CharacterForms.fullWidth($0) : $0 }
            let current = forms.firstIndex(of: segment.phrase.text)
            let next = current.flatMap { current in forms[current...].first { $0 != forms[current] } } ?? forms[0]
            segment.phrase.text = next
        }
        segment.isLearnable = form == .hiragana || form == .katakana
    }

    /// The text before a segment
    private func context(of index: Int, in segments: [Segment]) -> String {
        context + segments[..<index].map(\.phrase.text).joined()
    }

    private func lookUpCandidates(for segments: inout [Segment], at index: Int) {
        guard segments[index].candidates == nil else { return }
        let phrase = segments[index].phrase
        var texts = converter.candidates(for: phrase.reading, after: context(of: index, in: segments))
        texts += [phrase.reading, CharacterForms.katakana(phrase.reading), CharacterForms.halfWidthKatakana(phrase.reading)]
        texts += [CharacterForms.halfWidth(phrase.reading), CharacterForms.fullWidth(phrase.reading)]
        // The one shown now comes first, so that the next one is really another
        var seen = Set<String>()
        segments[index].candidates = ([phrase.text] + texts).filter { seen.insert($0).inserted }
    }

    private func choose(_ text: String, for segment: inout Segment) {
        segment.phrase.text = text
        segment.isLearnable = true
    }

    private func move(by offset: Int, in segment: inout Segment) {
        guard let texts = segment.candidates, !texts.isEmpty else { return }
        let index = texts.firstIndex(of: segment.phrase.text) ?? 0
        choose(texts[(index + offset + texts.count) % texts.count], for: &segment)
    }

    private func movePage(by offset: Int, in segment: inout Segment) {
        guard let texts = segment.candidates, let index = texts.firstIndex(of: segment.phrase.text) else { return }
        choose(texts[min(max(index + offset * Candidates.pageSize, 0), texts.count - 1)], for: &segment)
    }

    /// Make a phrase longer or shorter by one character, and convert what comes after it again
    private func resize(_ segments: inout [Segment], at index: Int, by offset: Int) {
        let rest = segments[index...].map(\.phrase.reading).joined()
        let length = segments[index].phrase.reading.count + offset
        guard length >= 1, length <= rest.count else { return }
        let reading = String(rest.prefix(length))
        let before = context(of: index, in: segments)
        let text = converter.candidates(for: reading, after: before).first ?? reading
        segments.replaceSubrange(index..., with: [Segment(phrase: ConvertedPhrase(text: text, reading: reading))])
        segments += converter.phrases(for: String(rest.dropFirst(length)), after: before + text).map { Segment(phrase: $0) }
    }

    // MARK: - While typing

    /// The conversion shown while typing, or nil if the kana are
    private func livePhrases() -> [ConvertedPhrase]? {
        guard settings.convertsWhileTyping, buffer.isCursorAtEnd, !buffer.beforeCursor.isEmpty else { return nil }
        return converter.phrases(for: buffer.beforeCursor, after: context)
    }

    private func updateSuggestions() {
        clearSuggestions()
        guard settings.predicts, buffer.isCursorAtEnd, buffer.beforeCursor.count >= 2 else { return }
        suggestions = converter.suggestions(for: buffer.beforeCursor, after: context)
    }

    private func clearSuggestions() {
        suggestions = []
        selectedSuggestion = nil
    }

    // MARK: - What to show

    public var marked: Marked {
        guard isComposing else { return Marked() }
        switch state {
        case .typing:
            if let selectedSuggestion {
                let text = suggestions[selectedSuggestion].text
                return Marked(parts: [Marked.Part(text: text, style: .focusedPhrase)], cursor: text.count)
            }
            if let live = livePhrases() {
                let text = live.map(\.text).joined() + buffer.pending
                return Marked(parts: [Marked.Part(text: text, style: .typing)], cursor: text.count)
            }
            return Marked(
                parts: [Marked.Part(text: buffer.text, style: .typing)], cursor: buffer.beforeCursor.count + buffer.pending.count)
        case .converting(let segments, let focus, _):
            let parts = segments.enumerated().map { index, segment in
                Marked.Part(text: segment.phrase.text, style: index == focus ? .focusedPhrase : .phrase)
            }
            // At the end of the phrase, so that the application scrolls to it
            return Marked(parts: parts, cursor: segments[...focus].reduce(0) { $0 + $1.phrase.text.count })
        }
    }

    /// The candidates to show, or nil for none
    public var candidates: Candidates? {
        guard isComposing else { return nil }
        guard case .converting(let segments, let focus, let showsCandidates) = state else {
            return suggestions.isEmpty ? nil : Candidates(texts: suggestions.map(\.text), selected: selectedSuggestion, position: 0)
        }
        guard showsCandidates, let texts = segments[focus].candidates else { return nil }
        return Candidates(
            texts: texts, selected: texts.firstIndex(of: segments[focus].phrase.text) ?? 0,
            position: segments[..<focus].reduce(0) { $0 + $1.phrase.text.count })
    }
}
