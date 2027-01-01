import Conversion
import Foundation
import XCTest
@testable import KeyboardTestHost

/// Presses keys in a random order and checks after each that no text was lost or entered twice, and that what the keyboard
/// shows fits together. It finds what comes only from an order nobody thought of a test for.
///
/// Every run of a PR presses the same keys. With RANDOM_OPERATIONS=<how many sequences> others are tried, and their first seed is in
/// the log; RANDOM_SEED repeats them. A failure lists the fewest operations that still give it
@MainActor
final class RandomOperationTests: XCTestCase {
    enum Operation: Equatable {
        case kana(String), direct(String), qwerty(String), snippet(String), emoji(String)
        case modify, delete, deleteToLineStart, deleteToLineEnd, space, enter, cursor(Int)
        case nextCandidate, candidate(Int), closePanel
        case switchTab, toggleLayout, shift, symbolPage, openEmoji, closeEmoji, pauseLearning
        /// The app changes a setting, and the keyboard appears again
        case setting(Int, Int)
        /// The user taps in the text being composed
        case tap(Int)
        /// The app empties the field, as when a message is sent
        case clearField
        /// Time for what was put off
        case wait

        var isSetting: Bool { if case .setting = self { true } else { false } }

        /// Whether it types something, or leaves the keys, so that a candidate selected beside them is committed
        var commitsSelection: Bool {
            switch self {
            case .kana, .direct, .qwerty, .snippet, .switchTab, .toggleLayout, .openEmoji, .pauseLearning: true
            default: false
            }
        }

        static func random(using random: inout SeededRandom) -> Operation {
            func pick(_ text: String) -> String { String(text.randomElement(using: &random) ?? "あ") }
            switch Int.random(in: 0..<1000, using: &random) {
            case ..<330: return .kana(pick("あいうかきさしすたつてなにのはひふまやよらりるわをんー、。"))
            case ..<380: return .direct(pick("1230→「・abc@:/"))
            case ..<500: return .qwerty(pick("abcdeghiknorstuy.,"))
            case ..<510: return .snippet(["定型文", "a b", "2行\nある"].randomElement(using: &random) ?? "")
            case ..<520: return .emoji(["😀", "👨‍👩‍👧", "🇯🇵"].randomElement(using: &random) ?? "")
            case ..<550: return .modify
            case ..<650: return .delete
            case ..<652: return .deleteToLineStart
            case ..<654: return .deleteToLineEnd
            case ..<710: return .space
            case ..<750: return .enter
            case ..<800: return .cursor([-2, -1, -1, 1, 1, 3].randomElement(using: &random) ?? 1)
            case ..<820: return .nextCandidate
            case ..<870: return .candidate(Int.random(in: 0..<6, using: &random))
            case ..<880: return .closePanel
            case ..<905: return .switchTab
            case ..<925: return .toggleLayout
            case ..<935: return .shift
            case ..<945: return .symbolPage
            case ..<950: return .openEmoji
            case ..<960: return .closeEmoji
            case ..<965: return .pauseLearning
            case ..<975: return .setting(Int.random(in: 0..<1000, using: &random), Int.random(in: 0..<1000, using: &random))
            case ..<985: return .tap(Int.random(in: 0..<5, using: &random))
            case ..<990: return .clearField
            default: return .wait
            }
        }
    }

    /// How the keyboard is set up for a sequence
    private struct Setup {
        /// Candidates arrive later, as on a device
        var convertsInBackground: Bool
        /// QWERTY also types Japanese
        var hasRomaji: Bool
        /// A wide screen with the candidates beside the keys: the keys can be pressed while a candidate is selected
        var hasCandidatesBeside: Bool

        init(seed: UInt64) {
            convertsInBackground = seed % 2 == 1
            hasRomaji = seed / 2 % 2 == 1
            hasCandidatesBeside = seed / 4 % 2 == 1
        }
    }

    private static let operationsPerSequence = 200
    /// Few on the simulator, where time is short: the same code runs on Linux
    #if os(iOS)
    private static let usualCount: UInt64 = 40
    #else
    private static let usualCount: UInt64 = 200
    #endif

    override func tearDown() async throws {
        KeyboardSettings.all.forEach { $0.reset() }
        KeyboardState.makeLetterInput = nil
        KeyboardState.boardOrder = nil
        KeyboardState.convertsInBackground = false
        KeyboardSettings.conversionEngine = .azooKey
        ConversionEngines.available = [.syrinx, .azooKey, .mozc]
        EngineFactory.available = [.syrinx, .azooKey, .mozc]
        for key in ["keyboard.layout", "keyboard.recentEmoji", "keyboard.learningPaused"] { UserDefaults.standard.removeObject(forKey: key) }
        UserDefaults.standard.set("flick", forKey: "keyboard.layout")
        KeyboardState().reloadSettings()
        try await super.tearDown()
    }

    func testNothingIsLostInAnyOrder() {
        let environment = ProcessInfo.processInfo.environment
        let count = environment["RANDOM_OPERATIONS"].flatMap(UInt64.init)
        var first: UInt64 = 1
        if count != nil {
            first = environment["RANDOM_SEED"].flatMap(UInt64.init) ?? UInt64.random(in: 0...UInt64(UInt32.max))
            print("RANDOM_SEED=\(first)")
        }
        let start = Date()
        var failures = 0
        let seeds = first..<first + (count ?? Self.usualCount)
        for seed in seeds {
            var random = SeededRandom(state: seed)
            let operations = (0..<Self.operationsPerSequence).map { _ in Operation.random(using: &random) }
            let setup = Setup(seed: seed)
            guard let problem = problem(in: operations, setup) else { continue }
            let fewest = fewest(operations, setup)
            XCTFail("""
            \(self.problem(in: fewest, setup) ?? problem)
            操作: \(fewest.map { "\($0)" }.joined(separator: " → "))
            シード\(seed)（あとから届く候補: \(setup.convertsInBackground)、ローマ字: \(setup.hasRomaji)、候補が横: \(setup.hasCandidatesBeside)）
            """)
            failures += 1
            if failures == 5 { return }
        }
        print("でたらめな操作: \(seeds.count)通り、\(seeds.count * Self.operationsPerSequence)回、\(Int(Date().timeIntervalSince(start)))秒")
    }

    /// The sequence without the operations the problem does not need
    private func fewest(_ operations: [Operation], _ setup: Setup) -> [Operation] {
        var operations = operations
        var size = operations.count / 2
        while size > 0 {
            var start = 0
            while start < operations.count {
                var shorter = operations
                shorter.removeSubrange(start..<min(start + size, operations.count))
                if problem(in: shorter, setup) != nil { operations = shorter } else { start += size }
            }
            size /= 2
        }
        return operations
    }

    // MARK: - One sequence

    private var state: KeyboardState!
    private var proxy: FakeTextProxy!
    private var engine: PartEngine!
    /// Whether everything before the cursor in the composing text was deleted
    private var isAtStart = false
    /// Settings that change the keys, not the engine
    private let settings = KeyboardSettings.all.filter { !["conversionEngine", "zenzaiEnabled", "zenzaiModel"].contains($0.key) && !$0.fileSamples.isEmpty }

    private func problem(in operations: [Operation], _ setup: Setup) -> String? {
        let descriptor = EngineDescriptor(id: EngineID(rawValue: "part"), name: "Part")
        KeyboardSettings.all.forEach { $0.reset() }
        engine = PartEngine()
        isAtStart = false
        ConversionEngines.available = [.azooKey, descriptor]
        EngineFactory.available = [EngineFactory(descriptor: descriptor) { [engine] _ in engine }]
        UserDefaults.standard.set("flick", forKey: "keyboard.layout")
        UserDefaults.standard.removeObject(forKey: "keyboard.learningPaused")
        KeyboardState.convertsInBackground = setup.convertsInBackground
        KeyboardState.makeLetterInput = setup.hasRomaji ? { RomajiLetterInput() } : nil
        KeyboardState.boardOrder = nil
        // The engine is shared by all keyboards of the process: go through another one, so that this one is made anew
        KeyboardSettings.conversionEngine = .azooKey
        KeyboardState().reloadSettings()
        KeyboardSettings.conversionEngine = descriptor.id
        if setup.hasCandidatesBeside { KeyboardSettings.wideAlignment = .candidatesRight }
        state = KeyboardState()
        if setup.hasCandidatesBeside { state.setRoom(width: 790, isShort: false) }
        proxy = FakeTextProxy()
        state.proxyOverride = proxy
        state.advanceToNextInputModeOverride = {}
        state.reloadSettings()
        defer { state.tearDown() }
        for operation in operations where isPossible(operation) {
            if let problem = perform(operation, setup) { return "\(operation): \(problem)" }
        }
        return nil
    }

    /// Whether what it presses is on the screen
    private func isPossible(_ operation: Operation) -> Bool {
        if state.isEmojiVisible {
            switch operation {
            case .emoji, .closeEmoji, .delete, .setting, .clearField, .wait: return true
            default: return false
            }
        }
        if state.isCandidatePanelOpen, !state.hasCandidatesBeside {
            switch operation {
            case .candidate, .nextCandidate, .closePanel, .enter, .space, .delete, .cursor, .clearField, .wait: return true
            default: return false
            }
        }
        switch operation {
        case .kana, .modify: return state.layout == .flick && state.tab == .kana
        case .direct: return state.tab == .number || state.layout == .flick && state.tab == .english
        case .qwerty: return state.layout == .qwerty && state.tab != .number
        case .symbolPage: return state.layout == .qwerty && state.tab == .number
        case .emoji, .closeEmoji, .nextCandidate, .closePanel: return false
        case .setting, .tap: return !state.isCandidatePanelOpen && (operation.isSetting || state.isComposing)
        case .candidate: return !state.barItems.isEmpty
        default: return true
        }
    }

    // MARK: - What each operation must do

    /// Performs it. Returns what is wrong afterwards
    private func perform(_ operation: Operation, _ setup: Setup) -> String? {
        let isSelectingBeside = state.isCandidatePanelOpen && state.hasCandidatesBeside
        var (before, composed) = (proxy.before, state.composingText)
        if isSelectingBeside, operation.commitsSelection {
            // What is shown is committed first
            state.waitForCandidates()
            if let candidate = state.selectedCandidate.map({ state.candidates[$0] }) {
                before += candidate.text
                composed = String(composed.dropFirst(candidate.coveredCount))
                isAtStart = false
            }
        }
        let (after, target) = (proxy.after, state.targetText)
        defer {
            switch operation {
            case .delete: break
            case .cursor(let offset): isAtStart = isAtStart && offset < 0
            // The keyboard follows a tap only strictly inside the text and where it is clear (ComposingCursor),
            // so its cursor may still be at the start
            case .tap: break
            default: if state.composingText != composed { isAtStart = false }
            }
        }
        // In romaji, letters turn into kana when the composition ends
        let isRomaji = setup.hasRomaji && state.isComposing && state.layout == .qwerty

        /// The text before the cursor must be this now
        func expect(_ expected: String, composing: String? = "") -> String? {
            if proxy.before != expected, !(isRomaji && proxy.before.hasPrefix(before)) { return "入力欄が「\(proxy.before)」になる（正しくは「\(expected)」）" }
            if let composing, state.composingText != composing, !isRomaji { return "入力中が「\(state.composingText)」になる（正しくは「\(composing)」）" }
            return nil
        }
        func committed(_ candidate: ConversionCandidate) -> String? {
            expect(before + candidate.text, composing: String(composed.dropFirst(candidate.coveredCount)))
        }

        var problem: String?
        switch operation {
        case .kana(let text):
            state.inputKana(text)
            problem = expect(before, composing: nil)
            if !composed.indices.map({ inserted(text, at: $0, in: composed) }).contains(state.composingText), state.composingText != composed + text {
                problem = problem ?? "入力中が「\(composed)」から「\(state.composingText)」になる"
            }
        case .direct(let text):
            state.inputDirect(text)
            problem = expect(before + composed + text)
        case .qwerty(let key):
            let isJapanese = state.tab == .kana && key.first?.isLetter == true && setup.hasRomaji
            let text = state.shift == .off ? key : key.uppercased()
            state.inputQwerty(key)
            if isJapanese {
                problem = expect(before, composing: nil)
                if !state.isComposing { problem = problem ?? "ローマ字が入らない" }
            } else if !(".,".contains(key) && before.hasSuffix(" ") && proxy.before == before.dropLast() + text) {
                // Punctuation takes the place of the space a completion put there
                problem = expect(before + composed + text)
            }
        case .snippet(let text):
            state.insertSnippet(Snippet(text: text))
            problem = expect(before + composed + text)
        case .emoji(let text):
            state.inputEmoji(text)
            problem = expect(before + text)
        case .modify:
            state.modifyLastCharacter()
            problem = expect(before, composing: nil)
            if state.composingText.count != composed.count { problem = problem ?? "入力中の文字数が変わる" }
        case .delete where isSelectingBeside:
            // Only back to the text as typed
            state.delete()
            problem = expect(before, composing: composed)
            if state.isCandidatePanelOpen { problem = problem ?? "候補を選んだままになる" }
        case .delete:
            state.delete()
            problem = expect(composed.isEmpty ? String(before.dropLast()) : before, composing: nil)
            // Nothing is left to delete before the cursor
            if isAtStart, state.composingText == composed { break }
            if !composed.isEmpty, !isRomaji, state.composingText.count != composed.count - 1 { problem = problem ?? "入力中の文字が1文字減らない" }
            isAtStart = target.count == 1 && composed.count > 1
        case .deleteToLineStart:
            state.deleteToLineStart()
            wait(0.12)
            let line = before.split(separator: "\n", omittingEmptySubsequences: false).last ?? ""
            problem = expect(!composed.isEmpty ? before : before.hasSuffix("\n") ? String(before.dropLast()) : String(before.dropLast(line.count)))
        case .deleteToLineEnd:
            state.deleteToLineEnd()
            wait(0.06)
            problem = expect(before, composing: composed)
        case .space:
            state.space()
            problem = expect(composed.isEmpty ? before + " " : before, composing: composed)
        case .enter:
            // It does so itself: after a deletion in the list, the first candidate of what is left is the one chosen
            state.waitForCandidates()
            let candidate = state.isComposing ? state.selectedCandidate.map { state.candidates[$0] } : nil
            state.enter()
            problem = candidate.map(committed) ?? expect(composed.isEmpty ? before + "\n" : before + composed)
        case .cursor(let offset):
            state.moveCursor(offset)
            if composed.isEmpty {
                if proxy.before + proxy.after != before + after { problem = "カーソルを動かすと文字が変わる" }
            } else {
                problem = expect(before, composing: composed)
            }
        case .nextCandidate:
            state.nextCandidate()
            problem = expect(before, composing: composed)
        case .candidate(let number):
            if state.isComposing {
                guard !state.candidates.isEmpty else { return nil }
                let index = number % state.candidates.count
                let candidate = state.candidates[index]
                state.tapCandidate(index)
                // One that is gone by the time it is tapped is ignored
                let isIgnored = setup.convertsInBackground && proxy.before == before && state.composingText == composed
                if !isIgnored { problem = committed(candidate) }
            } else {
                state.tapCompletion(number % state.completions.count)
                let kept = before.commonPrefix(with: proxy.before)
                let lost = before.dropFirst(kept.count)
                if lost.contains(where: \.isWhitespace) { problem = "補完で「\(lost)」が消える" }
            }
        case .closePanel:
            state.closeCandidatePanel()
            problem = expect(before, composing: composed)
        case .switchTab, .toggleLayout, .openEmoji, .pauseLearning:
            switch operation {
            case .switchTab: state.switchTab()
            case .toggleLayout: state.toggleLayout()
            case .openEmoji: state.openEmoji()
            default: state.toggleLearningPause()
            }
            problem = expect(before + composed)
        case .shift:
            state.toggleShift()
            problem = expect(before, composing: composed)
        case .symbolPage:
            state.toggleSymbolPage()
            problem = expect(before, composing: composed)
        case .closeEmoji:
            state.closeEmoji()
            problem = expect(before, composing: composed)
        case .setting(let number, let value):
            let setting = settings[number % settings.count]
            setting.apply(setting.fileSamples[value % setting.fileSamples.count])
            state.reloadSettings()
            // Turning off the layout in use commits the text
            problem = proxy.before == before ? expect(before, composing: composed) : expect(before + composed)
        case .tap(let position):
            proxy.tapInMarkedText(at: position)
            state.handleExternalTextChange()
            problem = expect(before, composing: composed)
        case .clearField:
            proxy.clearByHostApp()
            state.handleExternalTextChange()
            if state.isComposing || proxy.hasText { return "送信されたあとに、文字が残る" }
            return consistencyProblem(setup)
        case .wait:
            wait(0.001)
            problem = expect(before, composing: composed)
        }
        if problem == nil, proxy.after != after, ![.deleteToLineEnd].contains(operation), !isCursor(operation) {
            problem = "カーソルの後ろが「\(after)」から「\(proxy.after)」になる"
        }
        return problem ?? consistencyProblem(setup)
    }

    private func isCursor(_ operation: Operation) -> Bool {
        if case .cursor = operation { true } else { false }
    }

    private func inserted(_ text: String, at index: String.Index, in string: String) -> String {
        string[..<index] + text + string[index...]
    }

    private func wait(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
    }

    /// Whether what the keyboard shows and what is in the field fit together
    private func consistencyProblem(_ setup: Setup) -> String? {
        if let problem = engine.problem { return problem }
        guard state.isComposing else {
            if !proxy.marked.isEmpty { return "入力中でないのに、未確定の「\(proxy.marked)」が残る" }
            if !state.candidates.isEmpty || state.isCandidatePanelOpen || state.selectedCandidate != nil { return "入力中でないのに、候補が残る" }
            if !state.composingText.isEmpty { return "入力中でないのに、「\(state.composingText)」が残る" }
            return nil
        }
        let text = state.composingText
        if state.targetText.isEmpty || !text.hasPrefix(state.targetText) { return "変換の範囲が「\(state.targetText)」になる（入力中は「\(text)」）" }
        guard let selected = state.selectedCandidate else {
            return proxy.marked == text ? nil : "未確定の文字が「\(proxy.marked)」になる（入力中は「\(text)」）"
        }
        guard state.candidates.indices.contains(selected) else { return "選んだ候補がない" }
        // Until the new candidates arrive, the text is shown as it was typed
        if setup.convertsInBackground, proxy.marked == text { return nil }
        let candidate = state.candidates[selected]
        let shown = candidate.text + text.dropFirst(candidate.coveredCount)
        return proxy.marked == shown ? nil : "未確定の文字が「\(proxy.marked)」になる（選んだ候補は「\(shown)」）"
    }
}

/// Offers the whole reading, the first part of it and the reading as it is, and now and then nothing
final class PartEngine: ConversionEngine {
    private(set) var problem: String?
    private var issued = IssuedCandidates<String>()

    func candidates(for request: ConversionRequest) -> [ConversionCandidate] {
        issued.startRequest()
        let reading = request.reading
        guard reading.count % 9 != 8 else { return [] }
        return [("〈\(reading)〉", reading.count), ("［\(reading.prefix(2))］", 2), (reading, reading.count)].map { text, count in
            ConversionCandidate(text: text, coveredCount: count, reading: String(reading.prefix(count)), token: issued.issue(text), typed: reading)
        }
    }

    func commit(_ candidate: ConversionCandidate, learns: Bool) {
        if candidate.token != nil, issued.original(of: candidate) != candidate.text { problem = "前の読みの候補を確定する" }
    }

    func endComposition() {}
    func saveLearning() {}
    func resetLearning() {}
    func setUserDictionary(_ entries: [UserDictionaryEntry]) {}
}
