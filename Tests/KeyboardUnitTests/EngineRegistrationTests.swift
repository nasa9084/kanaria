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

    func testPassesTheEnginesOwnSettings() throws {
        type("か")
        XCTAssertTrue(try XCTUnwrap(settingsWhenMade)[option])
        state.commitAsIs()
        KeyboardSettings.setEngineOption(option, false)
        state.reloadSettings()
        XCTAssertFalse(try XCTUnwrap(engine.settings)[option])
    }

    /// One that cannot start, and one this app does not have
    func testFallsBackToAzooKey() {
        EngineFactory.available = [.syrinx, .azooKey, .mozc, EngineFactory(descriptor: descriptor) { _ in nil }]
        type("かんじ")
        XCTAssertTrue(state.candidates.contains { $0.text == "漢字" })
        ConversionEngines.available = [.syrinx, .azooKey, .mozc]
        XCTAssertEqual(KeyboardSettings.conversionEngine, .azooKey)
    }
}

/// Offers the first two characters in brackets
private final class MockEngine: ConversionEngine {
    private(set) var requests: [ConversionRequest] = []
    private(set) var commits: [(original: String?, learns: Bool)] = []
    private(set) var endedCompositions = 0
    private(set) var settings: EngineSettings?
    private var issued = IssuedCandidates<String>()

    func candidates(for request: ConversionRequest) -> [ConversionCandidate] {
        requests.append(request)
        issued.startRequest()
        let part = String(request.reading.prefix(2))
        return [ConversionCandidate(text: "<\(part)>", coveredCount: 2, reading: part, token: issued.issue(part), typed: request.reading)]
    }

    func commit(_ candidate: ConversionCandidate, learns: Bool) {
        commits.append((issued.original(of: candidate), learns))
    }

    func endComposition() { endedCompositions += 1 }
    func saveLearning() {}
    func resetLearning() {}
    func setUserDictionary(_ entries: [UserDictionaryEntry]) {}
    func apply(_ settings: EngineSettings) { self.settings = settings }
}
