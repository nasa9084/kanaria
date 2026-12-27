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

        // Flick: a reading, its candidates, and the choice
        open("flick", ["LAYOUT": "flick", "TEXT_BEFORE": "明日は"], waitFor: "flick-や")
        flick("や", dy: -40)
        flick("か", dx: -40)
        flick("か")
        touch(host.buttons["゛゜小"], "゛゜小")
        flick("は", dy: -40)
        flick("ら", dy: -40)
        chooseCandidate("雪が降る")

        // QWERTY: an emoji by its name
        open("emoji", ["LAYOUT": "qwerty", "TEXT_BEFORE": "See you tomorrow "], waitFor: "key-s")
        flick(".", dy: -40)
        for key in ["s", "m", "i"] { touch(element("key-\(key)"), key) }
        chooseCandidate("😄 smile")

        // The function keys with the sides exchanged
        let mirrored = ##"{"flick": ["delete", "left", "space", "enter", "dismiss", "right", "switch", "globe"], "##
            + ##""qwerty": ["enter", "left", "right", "space", "dismiss", "globe", "switch"]}"##
        open("mirrored", ["LAYOUT": "flick", "TEXT_BEFORE": "明日は雪が降る", "FUNCTION_KEYS": mirrored], waitFor: "flick-あ")

        for theme in ["snowlight", "ice", "fireplace", "sakura", "nightsky"] {
            open("theme-\(theme)", ["LAYOUT": "flick", "TEXT_BEFORE": "明日は雪が降る", "THEME": theme], waitFor: "flick-あ")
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
