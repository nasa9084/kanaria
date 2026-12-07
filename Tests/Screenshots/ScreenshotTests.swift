import XCTest

/// Takes the App Store screenshots with the real keyboard extension in Kanaria's test-typing field.
/// The workflow enables the keyboard in the simulator settings and fixes the status bar before this runs.
/// The app is launched with made-up snippets (DemoData, Debug builds only). Each screenshot is kept as an
/// attachment of the result bundle, named like "01-flick"
final class ScreenshotTests: XCTestCase {
    private let app = XCUIApplication()

    func testTakeScreenshots() {
        continueAfterFailure = false
        executionTimeAllowance = 900
        app.launchArguments = ["-KanariaDemoData", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()

        // 1. Flick: a reading being typed, with its candidates
        let field = app.textViews.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 30), "試し打ちの欄が出ない")
        field.tap()
        XCTAssertTrue(element("flick-あ").waitForExistence(timeout: 90), "Kanaria のキーボードが出ない")
        // あした (あ, さ to the left = し, た)
        flick("あ")
        flick("さ", dx: -40)
        flick("た")
        XCTAssertTrue(element("candidate-1").waitForExistence(timeout: 30), "変換の候補が出ない")
        sleep(2)
        snapshot("01-flick")

        // 2. QWERTY: the rest of a word being typed is offered
        element("candidate-0").tap()
        sleep(1)
        app.buttons["消去"].firstMatch.tap()
        field.tap()
        element("globe").tap()
        XCTAssertTrue(element("key-h").waitForExistence(timeout: 15), "QWERTY に切り替わらない")
        for key in ["h", "e", "l"] {
            element("key-\(key)").tap()
        }
        XCTAssertTrue(element("candidate-0").waitForExistence(timeout: 15), "単語の続きの候補が出ない")
        sleep(2)
        snapshot("02-qwerty")

        // 3. Snippets registered in the app
        app.terminate()
        app.launch()
        let snippets = app.buttons["定型文"].firstMatch
        XCTAssertTrue(snippets.waitForExistence(timeout: 30), "定型文の行が出ない")
        snippets.tap()
        XCTAssertTrue(app.staticTexts["よろしくお願いいたします。"].firstMatch.waitForExistence(timeout: 15), "デモの定型文が出ない")
        sleep(1)
        snapshot("03-snippets")

        // 4. The app's settings screen
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["定型文"].firstMatch.waitForExistence(timeout: 30))
        sleep(1)
        snapshot("04-settings")
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func flick(_ key: String, dx: CGFloat = 0, dy: CGFloat = 0) {
        let start = element("flick-\(key)").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        if dx == 0, dy == 0 {
            start.tap()
        } else {
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: dy)))
        }
        usleep(400_000)
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
