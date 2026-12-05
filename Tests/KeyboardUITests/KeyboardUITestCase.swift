import XCTest

/// The base for tests that actually tap and flick the keyboard placed in the test app
class KeyboardUITestCase: XCTestCase {
    var app: XCUIApplication!

    /// The app launched by the previous test, and its environment variables.
    /// With the same environment variables, do not relaunch; return to the same state as right after launch with the test app's "reset" (over 10 seconds faster each time)
    private static var running: (app: XCUIApplication, environment: [String: String])?

    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        // After a failed test the state is unknown, so relaunch in the next test.
        // Do not use testRun.hasSucceeded here: it stays false until the run has stopped, which is after tearDown,
        // so it was false for every test. The app was then terminated after every test, the reuse above never happened,
        // and every test paid for a terminate plus a launch (the steps where the simulator sometimes hangs).
        // Only forget the app here. The next launch() terminates it and waits until it has exited
        if let run = testRun, run.totalFailureCount > 0 || run.unexpectedExceptionCount > 0 {
            Self.running = nil
        }
    }

    /// Launch. settings are environment variables passed to the test app's TestSettings (LAYOUT, SNIPPETS, and so on)
    func launch(
        before: String = "", after: String = "", clipboard: String? = nil,
        settings: [String: String] = [:], waitFor key: String = "flick-あ"
    ) {
        var environment = settings
        environment["TEXT_BEFORE"] = before
        environment["TEXT_AFTER"] = after
        if let clipboard {
            environment["CLIPBOARD"] = clipboard
        }
        if let running = Self.running, running.environment == environment, running.app.state == .runningForeground {
            app = running.app
            element("reset").tap()
            let text = "C:\((before + "|" + after).replacingOccurrences(of: "\n", with: "⏎"))"
            XCTAssertTrue(wait(for: element("committed"), "label == %@", text), "リセットで入力欄が戻らない")
            XCTAssertTrue(wait(for: element("marked"), "label == %@", "M:"), "リセットで入力中の文字が消えない")
        } else {
            // Terminate the previous app first (waiting for it to finish when launching a new one sometimes made the launch fail)
            let previous: XCUIApplication = Self.running?.app ?? app ?? XCUIApplication()
            Self.running = nil
            app = XCUIApplication()
            app.launchEnvironment = environment
            launchAfterTerminating(previous)
            Self.running = (app, environment)
            XCTAssertTrue(element(key).waitForExistence(timeout: 20), "キーボードが出ない（\(key)）")
            warmUp(key, before: before, after: after)
        }
        XCTAssertTrue(element(key).waitForExistence(timeout: 20), "キーボードが出ない（\(key)）")
    }

    /// Launch app once the previous instance has fully exited, and wait until it is in the foreground.
    /// If it does not reach the foreground, terminate it and launch once more (a bounded retry of the launch step only;
    /// the test itself is not retried)
    private func launchAfterTerminating(_ previous: XCUIApplication) {
        terminateAndWait(previous)
        app.launch()
        if app.wait(for: .runningForeground, timeout: 30) { return }
        terminateAndWait(app)
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "テスト用アプリが前面に出ない")
    }

    private func terminateAndWait(_ target: XCUIApplication) {
        // Only for a running instance (an app that is not installed reports notRunning or unknown)
        guard [.runningForeground, .runningBackground, .runningBackgroundSuspended].contains(target.state) else { return }
        // The instance can exit between the state check and terminate() (seen as "Failed to terminate ...:0" when the
        // previous test's app went away). That is the state we want, so do not let it fail the test.
        // Whether the app is really gone is checked by waiting for notRunning, and launch() reports a real problem
        let options = XCTExpectedFailure.Options()
        options.isStrict = false
        let continued = continueAfterFailure
        continueAfterFailure = true
        XCTExpectFailure("終わりかけのアプリの terminate が失敗することがある", options: options) {
            target.terminate()
        }
        continueAfterFailure = continued
        _ = target.wait(for: .notRunning, timeout: 30)
    }

    /// Right after launch, the first tap sometimes did not arrive. Press until a key responds (up to 3 times), then restore with a reset
    private func warmUp(_ key: String, before: String, after: String) {
        let initial = "C:\((before + "|" + after).replacingOccurrences(of: "\n", with: "⏎"))"
        for _ in 0..<3 {
            element(key).tap()
            if wait(for: element("marked"), "label != %@", "M:", timeout: 4)
                || wait(for: element("committed"), "label != %@", initial, timeout: 1) {
                break
            }
        }
        element("reset").tap()
        XCTAssertTrue(wait(for: element("committed"), "label == %@", initial), "リセットで入力欄が戻らない")
        XCTAssertTrue(wait(for: element("marked"), "label == %@", "M:"), "リセットで入力中の文字が消えない")
    }

    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    var committed: String { String(element("committed").label.dropFirst(2)) }
    var marked: String { String(element("marked").label.dropFirst(2)) }

    /// Wait until the display satisfies the condition (machines on Actions are slow when busy, so wait longer).
    /// While the simulator stalls, a single query can take 15 to 20 seconds, and a 15-second wait failed even though
    /// the display already showed the expected text. The wait ends as soon as the condition holds, so a longer limit costs nothing
    func wait(
        for element: XCUIElement, _ format: String, _ arguments: CVarArg..., timeout: TimeInterval = 30
    ) -> Bool {
        let predicate = NSPredicate(format: format, argumentArray: arguments)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Wait until the committed text becomes expected (newline is ⏎, cursor is |)
    func waitForCommitted(_ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            wait(for: element("committed"), "label == %@", "C:\(expected)"),
            "確定した文字が「\(expected)」にならない（実際: \(committed)）", file: file, line: line
        )
    }

    func waitForMarked(_ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            wait(for: element("marked"), "label == %@", "M:\(expected)"),
            "変換中の文字が「\(expected)」にならない（実際: \(marked)）", file: file, line: line
        )
    }

    func waitForExistence(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(identifier).waitForExistence(timeout: 30), "\(identifier) が出ない", file: file, line: line)
    }

    /// Press a key, move quickly in the given direction, and release
    func flick(_ identifier: String, dx: CGFloat = 0, dy: CGFloat = 0) {
        let start = element(identifier).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: dy)))
    }

    /// Flick on the delete key. Move fast so that the continuous deletion from holding (after 0.4 seconds) does not start
    func flickDelete(dx: CGFloat = 0, dy: CGFloat = 0) {
        let start = element("delete").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(
            forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: dy)),
            withVelocity: 1000, thenHoldForDuration: 0.05
        )
    }

    func tapKey(_ center: String) {
        element("flick-\(center)").tap()
    }

    /// Type kana with taps and flicks (only the characters used in tests)
    func typeKana(_ text: String) {
        let keys: [Character: (String, CGFloat, CGFloat)] = [
            "あ": ("あ", 0, 0), "い": ("あ", -40, 0), "う": ("あ", 0, -40),
            "か": ("か", 0, 0), "き": ("か", -40, 0), "さ": ("さ", 0, 0), "し": ("さ", -40, 0),
            "た": ("た", 0, 0), "は": ("は", 0, 0), "ん": ("わ", 0, -40),
        ]
        // One character at a time, checking that it went in before typing the next (so we can tell which character failed)
        var typed = marked
        for character in text {
            guard let (key, dx, dy) = keys[character] else { return XCTFail("\(character) の打ち方がない") }
            if dx == 0, dy == 0 {
                tapKey(key)
            } else {
                flick("flick-\(key)", dx: dx, dy: dy)
            }
            typed.append(character)
            waitForMarked(typed)
        }
    }

    /// From the candidate strip, tap a candidate starting with an emoji (such as "🤔 thinking")
    func tapEmojiCandidate(_ emoji: String, file: StaticString = #filePath, line: UInt = #line) {
        let candidate = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'candidate-' AND label BEGINSWITH %@", emoji))
            .firstMatch
        XCTAssertTrue(candidate.waitForExistence(timeout: 30), "\(emoji) が候補に出ない", file: file, line: line)
        candidate.tap()
    }

    /// Type "かんじ" (a length with many candidates where the conversion range can be changed)
    func typeKanji() {
        typeKana("かんし")
        app.buttons["゛゜小"].tap()
        waitForMarked("かんじ")
    }
}
