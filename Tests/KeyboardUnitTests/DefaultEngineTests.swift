import Conversion
import XCTest
@testable import KeyboardTestHost

/// The engine while none has been chosen: Syrinx for new users, and still azooKey for those who used Kanaria before 1.5
@MainActor
final class DefaultEngineTests: XCTestCase {
    private var own: UserDefaults!
    private var suite = ""
    private var learningDirectory: URL!

    override func setUp() async throws {
        suite = "DefaultEngineTests-\(UUID().uuidString)"
        own = try XCTUnwrap(UserDefaults(suiteName: suite))
        learningDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        AppGroup.defaults.removeObject(forKey: "keyboard.conversionEngine")
        XCTAssertFalse(KeyboardSettings.hasChosenEngine)
    }

    override func tearDown() async throws {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: learningDirectory)
        UserDefaults.standard.removeObject(forKey: DefaultEngine.decidedKey)
        KeyboardSettings.conversionEngine = .azooKey
    }

    func testAppDecides() async {
        XCTAssertEqual(DefaultEngine.decidedByApp(isKeyboardAdded: false, hasSettings: false), .syrinx)
        XCTAssertEqual(DefaultEngine.decidedByApp(isKeyboardAdded: true, hasSettings: true), .azooKey)
        XCTAssertEqual(DefaultEngine.decidedByApp(isKeyboardAdded: false, hasSettings: true), .azooKey)
        XCTAssertNil(DefaultEngine.decidedByApp(isKeyboardAdded: true, hasSettings: false))
    }

    func testAppKeepsTheChosenEngine() async {
        KeyboardSettings.conversionEngine = .mozc
        DefaultEngine.decideInApp(isKeyboardAdded: false, own: own)
        XCTAssertEqual(KeyboardSettings.conversionEngine, .mozc)
    }

    /// What is stored later says nothing about whether the user is new
    func testAppDecidesOnlyTheFirstTime() async {
        own.set(true, forKey: DefaultEngine.checkedKey)
        DefaultEngine.decideInApp(isKeyboardAdded: false, own: own)
        XCTAssertFalse(KeyboardSettings.hasChosenEngine)
    }

    func testKeyboardUsesSyrinxTheFirstTimeAndKeepsIt() async throws {
        DefaultEngine.decideInKeyboard(learningDirectory: learningDirectory, hasFullAccess: false, own: own)
        XCTAssertEqual(own.string(forKey: DefaultEngine.decidedKey), "syrinx")
        XCTAssertFalse(KeyboardSettings.hasChosenEngine)
        // The engine has made its folder by the next time. With Full Access turned on, the app gets to know
        try FileManager.default.createDirectory(at: learningDirectory, withIntermediateDirectories: true)
        DefaultEngine.decideInKeyboard(learningDirectory: learningDirectory, hasFullAccess: true, own: own)
        XCTAssertTrue(KeyboardSettings.hasChosenEngine)
        XCTAssertEqual(KeyboardSettings.conversionEngine, .syrinx)
    }

    func testKeyboardUsedBeforeKeepsAzooKey() async throws {
        try FileManager.default.createDirectory(at: learningDirectory, withIntermediateDirectories: true)
        DefaultEngine.decideInKeyboard(learningDirectory: learningDirectory, hasFullAccess: true, own: own)
        XCTAssertEqual(KeyboardSettings.conversionEngine, .azooKey)
    }

    func testKeyboardKeepsTheChosenEngine() async {
        KeyboardSettings.conversionEngine = .mozc
        DefaultEngine.decideInKeyboard(learningDirectory: learningDirectory, hasFullAccess: true, own: own)
        XCTAssertEqual(KeyboardSettings.conversionEngine, .mozc)
        XCTAssertNil(own.string(forKey: DefaultEngine.decidedKey))
    }

    /// Without Full Access only the keyboard's own defaults hold what it decided
    func testSettingFallsBackToTheKeyboardsDecision() async {
        XCTAssertEqual(KeyboardSettings.conversionEngine, .azooKey)
        UserDefaults.standard.set("syrinx", forKey: DefaultEngine.decidedKey)
        XCTAssertEqual(KeyboardSettings.conversionEngine, .syrinx)
        KeyboardSettings.conversionEngine = .mozc
        XCTAssertEqual(KeyboardSettings.conversionEngine, .mozc)
    }
}
