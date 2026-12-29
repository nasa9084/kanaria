import Conversion
import XCTest
@testable import KeyboardTestHost

/// The keyboard with an engine it knows nothing about: only a descriptor and a factory are registered
final class EngineRegistrationTests: KeyboardStateTestCase {
    private var engine: MockEngine!
    private var settingsWhenMade: EngineSettings?
    private let option = EngineOption(id: "mockOption", title: "オプション", explanation: "")
    private lazy var descriptor = EngineDescriptor(id: EngineID(rawValue: "mock"), name: "Mock", options: [option])

    override func setUp() async throws {
        try await super.setUp()
        let engine = MockEngine()
        self.engine = engine
        KeyboardSettings.setEngineOption(option, true)
        ConversionEngines.available = [.syrinx, .azooKey, .mozc, descriptor]
        EngineFactory.available = [.syrinx, .azooKey, .mozc, EngineFactory(descriptor: descriptor) { [unowned self] settings in
            settingsWhenMade = settings
            return engine
        }]
        KeyboardSettings.conversionEngine = descriptor.id
        state.reloadSettings()
    }

    override func tearDown() async throws {
        state.commitAsIs()
        KeyboardSettings.setEngineOption(option, false)
        KeyboardSettings.learningMode = .learn
        KeyboardSettings.functionKeyLayout = FunctionKeyLayout()
        KeyboardSettings.layouts = .both
        KeyboardSettings.pausedLearningMode = .keep
        KeyboardSettings.conversionEngine = .azooKey
        ConversionEngines.available = [.syrinx, .azooKey, .mozc]
        EngineFactory.available = [.syrinx, .azooKey, .mozc]
        state.reloadSettings()
        try await super.tearDown()
    }

    func testAsksForTheRangeUpToTheCursor() throws {
        proxy.reset(before: "明日の")
        type("かんじ")
        var request = try XCTUnwrap(engine.requests.last)
        XCTAssertEqual(request.reading, "かんじ")
        XCTAssertEqual(request.leftContext, "明日の")
        XCTAssertTrue(request.allowsPrediction)
        state.moveCursor(-1)
        request = try XCTUnwrap(engine.requests.last)
        XCTAssertEqual(request.reading, "かん")
        XCTAssertFalse(request.allowsPrediction)
    }

    /// The candidate covers the first two characters, and the engine gets back the one it gave
    func testCommitsAPartAndConvertsTheRest() throws {
        type("かんじ")
        XCTAssertEqual(state.candidates.first?.text, "<かん>")
        state.tapCandidate(0)
        XCTAssertEqual(proxy.committed, "<かん>")
        XCTAssertEqual(engine.commits.map(\.original), ["かん"])
        XCTAssertEqual(engine.commits.map(\.learns), [true])
        XCTAssertEqual(engine.requests.last?.reading, "じ")
        state.tapCandidate(0)
        XCTAssertFalse(state.isComposing)
        XCTAssertGreaterThan(engine.endedCompositions, 0)
    }

    func testTellsTheEngineNotToLearnInAPasswordField() {
        proxy.textContentType = .password
        type("か")
        state.tapCandidate(0)
        XCTAssertEqual(engine.commits.map(\.learns), [false])
    }

    func testTellsTheEngineHowToLearn() {
        for (mode, learns, usesLearning) in [
            (KeyboardSettings.LearningMode.learn, true, true), (.keep, false, true), (.ignore, false, false),
        ] {
            KeyboardSettings.learningMode = mode
            state.reloadSettings()
            type("か")
            XCTAssertEqual(engine.requests.last?.usesLearning, usesLearning, "\(mode)")
            state.tapCandidate(0)
            XCTAssertEqual(engine.commits.last?.learns, learns, "\(mode)")
            type("き")
            state.commitAsIs()
            XCTAssertEqual(engine.typed.last?.hasSuffix("|き|\(learns)"), true, "\(mode)")
        }
    }

    /// The key placed among the function keys
    func testStopsLearningForAWhile() {
        var functionKeys = FunctionKeyLayout()
        functionKeys.replaceByLearning(.dismiss, on: .flick)
        KeyboardSettings.functionKeyLayout = functionKeys
        state.reloadSettings()
        XCTAssertFalse(state.isLearningPaused)
        type("か")
        state.toggleLearningPause()
        // What was being typed is committed before the change
        XCTAssertEqual(engine.typed.last?.hasSuffix("|か|true"), true)
        XCTAssertFalse(state.isComposing)
        XCTAssertTrue(state.isLearningPaused)
        type("か")
        XCTAssertEqual(engine.requests.last?.usesLearning, true)
        state.tapCandidate(0)
        XCTAssertEqual(engine.commits.last?.learns, false)

        KeyboardSettings.pausedLearningMode = .ignore
        state.reloadSettings()
        XCTAssertTrue(state.isLearningPaused, "次に出したときに、学習が再開している")
        type("か")
        XCTAssertEqual(engine.requests.last?.usesLearning, false)
        state.toggleLearningPause()
        type("か")
        XCTAssertEqual(engine.requests.last?.usesLearning, true)

        // Without the key there is no way to start again, so it does not stay stopped
        state.toggleLearningPause()
        KeyboardSettings.layouts = .qwerty
        state.reloadSettings()
        XCTAssertFalse(state.isLearningPaused, "使わない配列にだけキーがあるのに、止まったままになっている")
        KeyboardSettings.layouts = .both
        state.reloadSettings()
        state.toggleLearningPause()
        XCTAssertTrue(state.isLearningPaused)
        KeyboardSettings.functionKeyLayout = FunctionKeyLayout()
        state.reloadSettings()
        XCTAssertFalse(state.isLearningPaused)
    }

    func testTellsTheEngineWhatWasCommittedAsTyped() {
        proxy.reset(before: "明日の")
        type("か")
        state.commitAsIs()
        XCTAssertEqual(engine.typed, ["明日の|か|true"])
        proxy.textContentType = .password
        type("き")
        state.commitAsIs()
        XCTAssertEqual(engine.typed.last?.hasSuffix("|き|false"), true)
    }

    /// Only when all of it is deleted, and only once
    func testTellsTheEngineWhenTheLastCommitIsDeleted() {
        type("か")
        state.tapCandidate(0)
        XCTAssertEqual(proxy.committed, "<か>")
        state.delete()
        state.delete()
        XCTAssertEqual(engine.unlearned, 0)
        state.delete()
        XCTAssertEqual(engine.unlearned, 1)
        state.delete()
        XCTAssertEqual(engine.unlearned, 1)
    }

    func testPassesTheEnginesOwnSettings() throws {
        type("か")
        XCTAssertTrue(try XCTUnwrap(settingsWhenMade)[option])
        state.commitAsIs()
        KeyboardSettings.setEngineOption(option, false)
        state.reloadSettings()
        XCTAssertFalse(try XCTUnwrap(engine.settings)[option])
    }

    // Needs the words of azooKey
    #if os(iOS)
    /// One that cannot start, and one this app does not have
    func testFallsBackToAzooKey() {
        EngineFactory.available = [.syrinx, .azooKey, .mozc, EngineFactory(descriptor: descriptor) { _ in nil }]
        type("かんじ")
        XCTAssertTrue(state.candidates.contains { $0.text == "漢字" })
        ConversionEngines.available = [.syrinx, .azooKey, .mozc]
        XCTAssertEqual(KeyboardSettings.conversionEngine, .azooKey)
    }
    #endif
}

/// Offers the first two characters in brackets, or the words given
final class MockEngine: ConversionEngine {
    private(set) var requests: [ConversionRequest] = []
    private(set) var commits: [(original: String?, learns: Bool)] = []
    /// The text before, the reading, and whether to learn
    private(set) var typed: [String] = []
    private(set) var unlearned = 0
    private(set) var endedCompositions = 0
    private(set) var settings: EngineSettings?
    var words: [String] = []
    private var issued = IssuedCandidates<String>()

    func candidates(for request: ConversionRequest) -> [ConversionCandidate] {
        requests.append(request)
        issued.startRequest()
        if !words.isEmpty {
            return words.map {
                ConversionCandidate(
                    text: $0, coveredCount: request.reading.count, reading: request.reading, token: issued.issue($0), typed: request.reading
                )
            }
        }
        let part = String(request.reading.prefix(2))
        return [ConversionCandidate(text: "<\(part)>", coveredCount: 2, reading: part, token: issued.issue(part), typed: request.reading)]
    }

    func commit(_ candidate: ConversionCandidate, learns: Bool) {
        commits.append((issued.original(of: candidate), learns))
    }

    func commitAsTyped(_ reading: String, after leftContext: String, learns: Bool) { typed.append("\(leftContext)|\(reading)|\(learns)") }
    func unlearnLastCommit() { unlearned += 1 }
    func endComposition() { endedCompositions += 1 }
    func saveLearning() {}
    func resetLearning() {}
    func setUserDictionary(_ entries: [UserDictionaryEntry]) {}
    func apply(_ settings: EngineSettings) { self.settings = settings }
}
