import XCTest

/// Temporary: find out why the tap on a symbol is sometimes lost in testFlickSymbols
final class ProbeUITests: AppUITestCase {
    private func log(_ text: String) {
        XCTContext.runActivity(named: "PROBE \(text)") { _ in }
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testProbe() {
        for round in 1...3 {
            launch("keyboard")
            let link = element("flick-symbols")
            scrollTo(link)
            link.tap()
            let ya = element("flick-symbol-key-や")
            assertExists(ya, "no picture")
            ya.tap()
            let left = element("flick-symbol-direction-1")
            scrollTo(left)
            let choice = element("flick-symbol-choice-（")
            log("\(round) before scroll choice=\(choice.exists ? "\(choice.frame)" : "none") left=\(left.frame)")
            scrollTo(choice)
            log("\(round) app=\(app.frame) nav=\(app.navigationBars.firstMatch.frame) choice=\(choice.frame) left=\(left.exists ? "\(left.frame)" : "none")")
            shot("round\(round)-before")
            choice.tap()
            for wait in 0..<3 {
                log("\(round) after tap \(wait): left=\(left.exists ? "\(left.value ?? "nil") \(left.frame)" : "none") selected=\(choice.isSelected) choice=\(choice.frame)")
            }
            shot("round\(round)-after")
            if !choice.isSelected {
                choice.tap()
                log("\(round) second tap: selected=\(choice.isSelected) choice=\(choice.frame)")
                shot("round\(round)-second")
            }
        }
        XCTFail("probe done")
    }
}
