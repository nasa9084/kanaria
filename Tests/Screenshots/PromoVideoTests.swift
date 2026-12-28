import XCTest

/// Operates the keyboard while the workflow records the simulator's screen, for a short video in posts.
/// Every touch is logged with its time and place ("PROMO time kind x y label"), to draw the finger afterwards
final class PromoVideoTests: XCTestCase {
    private let host = XCUIApplication(bundleIdentifier: "tech.web-apps.kanaria.tests.KeyboardTestHost")

    func testRecordScenes() throws {
        continueAfterFailure = false
        executionTimeAllowance = 600
        // The test host does not decide on an engine itself, and would use azooKey
        host.launchArguments = ["-defaultConversionEngine", "syrinx"]

        // Snippets: the list opens from the globe key, and the finger slides into a category
        let snippets = "挨拶>おはようございます|挨拶>よろしくお願いします|挨拶>お疲れさまです|仕事>承知しました|今から帰ります|ありがとうございます"
        open("snippets", ["LAYOUT": "flick", "SNIPPETS": snippets], waitFor: "globe")
        let globe = element("globe")
        let start = globe.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        log("globe", globe.frame.midX, globe.frame.midY, "globe")
        start.press(
            forDuration: 1.2, thenDragTo: start.withOffset(CGVector(dx: 230, dy: -38)),
            withVelocity: 120, thenHoldForDuration: 1
        )
        log("done", 0, 0, "globe")
        sleep(2)
        // In case the slide ends on another row
        open("snippets-menu", ["LAYOUT": "flick", "SNIPPETS": snippets, "SNIPPET_MENU": "90,125 250,160"], waitFor: "flick-あ")

        // QWERTY flicks: up for a capital, down for a digit
        open("qwerty-flick", ["LAYOUT": "qwerty", "TEXT_BEFORE": "Gate ", "QWERTY_FLICK_UPPERCASE": "1", "QWERTY_FLICK_DIGITS": "1"], waitFor: "key-q")
        for (key, dy) in [("b", CGFloat(-40)), ("q", 40), ("w", 40)] {
            let target = element("key-\(key)")
            let from = target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            log("flick", target.frame.midX, target.frame.midY, key)
            from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: dy)))
            sleep(1)
        }

        // The places on a wide screen
        for place in ["leading", "center", "trailing", "both"] {
            open("wide-\(place)", ["LAYOUT": "flick", "WIDE_ALIGNMENT": place, "HOST_WIDTH": "790"], waitFor: "flick-あ")
        }
        log("end", 0, 0, "end")
        host.terminate()
    }

    private func open(_ name: String, _ settings: [String: String], waitFor key: String) {
        host.terminate()
        host.launchEnvironment = settings.merging(["SCREENSHOT": "1"]) { $1 }
        host.launch()
        XCTAssertTrue(element(key).waitForExistence(timeout: 60), "\(name) のキーボードが出ない")
        sleep(2)
        log("scene", 0, 0, name)
        sleep(2)
    }

    private func element(_ identifier: String) -> XCUIElement {
        host.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func flick(_ key: String, dx: CGFloat = 0, dy: CGFloat = 0) {
        let target = element("flick-\(key)")
        guard dx != 0 || dy != 0 else { return touch(target, key) }
        let frame = target.frame
        let start = target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        log("flick", frame.midX, frame.midY, "\(key),\(Int(dx)),\(Int(dy))")
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: dx, dy: dy)))
        log("done", frame.midX, frame.midY, key)
    }

    private func touch(_ target: XCUIElement, _ label: String) {
        let frame = target.frame
        log("tap", frame.midX, frame.midY, label)
        target.tap()
        log("done", frame.midX, frame.midY, label)
    }

    private func chooseCandidate(_ text: String) {
        XCTAssertTrue(element("candidate-0").waitForExistence(timeout: 30), "候補が出ない")
        sleep(2)
        let index = (0..<5).first { element("candidate-\($0)").exists && element("candidate-\($0)").label == text }
        log("candidate", 0, 0, "\(index.map(String.init) ?? "none") \(element("candidate-0").label)")
        touch(element("candidate-\(index ?? 0)"), text)
        sleep(2)
    }

    private func log(_ kind: String, _ x: CGFloat, _ y: CGFloat, _ label: String) {
        NSLog("PROMO %.3f %@ %.1f %.1f %@", Date().timeIntervalSince1970, kind, x, y, label)
    }
}
