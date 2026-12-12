import UIKit
import XCTest

// Probe (suite extension-e2e-lexicon): what iOS gives the keyboard as the supplementary lexicon
// (requestSupplementaryLexicon). The keyboard writes what it got to its log ("レキシコン"), and run-tests.sh
// copies those lines to the job summary. These tests only set up the simulator and show the keyboard; they do not check the contents.

/// Words registered in the simulator's user dictionary (Settings → General → Keyboard → Text Replacement)
enum LexiconProbeWords {
    /// (word, reading). One with a hiragana reading and one with a katakana reading
    static let entries: [(word: String, reading: String)] = [
        ("鰯雲", "いわしぐも"),
        ("金糸雀", "カナリア"),
    ]
}

/// Drives the Settings app (labels in English and Japanese, since the simulator's language may be either)
class SettingsDriver {
    let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    let testCase: XCTestCase

    init(_ testCase: XCTestCase) {
        self.testCase = testCase
    }

    func launch() {
        settings.terminate()
        settings.launch()
        _ = settings.wait(for: .runningForeground, timeout: 30)
    }

    func dump(_ when: String) {
        print("LEXICON[\(when)] 設定アプリの画面:\n" + settings.debugDescription.split(separator: "\n").prefix(150).joined(separator: "\n"))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = when
        attachment.lifetime = .keepAlways
        testCase.add(attachment)
    }

    /// An element with one of the labels. Skips the navigation bar's title
    /// (in Japanese the "キーボード" screen also has a "キーボード" row)
    func element(_ labels: [String]) -> XCUIElement {
        let matches = settings.descendants(matching: .any)
            .matching(NSPredicate(
                format: "(label IN %@ OR identifier IN %@) AND elementType != %d",
                labels, labels, XCUIElement.ElementType.navigationBar.rawValue
            ))
        let bars = settings.navigationBars.allElementsBoundByIndex.map(\.frame)
        for index in 0..<min(matches.count, 10) {
            let candidate = matches.element(boundBy: index)
            let frame = candidate.frame
            if bars.contains(where: { $0.intersects(frame) }) { continue }
            return candidate
        }
        return matches.firstMatch
    }

    /// Tap a row, scrolling down until it can be pressed
    @discardableResult
    func open(_ labels: [String], file: StaticString = #filePath, line: UInt = #line) -> Bool {
        _ = element(labels).waitForExistence(timeout: 10)
        var target = element(labels)
        for _ in 0..<10 where !(target.exists && target.isHittable) {
            settings.swipeUp()
            target = element(labels)
        }
        guard target.exists, target.isHittable else {
            dump("見つからない-\(labels.first ?? "")")
            XCTFail("設定アプリに「\(labels.joined(separator: " / "))」が見つからない", file: file, line: line)
            return false
        }
        target.tap()
        return true
    }

    /// Put text into a field: typeText first, and if that did not work (characters the current keyboard cannot type), paste it
    func enter(_ text: String, into field: XCUIElement) {
        field.tap()
        field.typeText(text)
        if (field.value as? String)?.contains(text) == true { return }
        print("LEXICON typeText で「\(text)」が入らなかった（値: \(String(describing: field.value))）。貼り付けを試す")
        UIPasteboard.general.string = text
        field.press(forDuration: 1.2)
        let paste = element(["Paste", "ペースト"])
        if paste.waitForExistence(timeout: 5) {
            paste.tap()
        }
        let allow = element(["Allow Paste", "ペーストを許可"])
        if allow.waitForExistence(timeout: 3) {
            allow.tap()
        }
    }

    func openKeyboardSettings() -> Bool {
        launch()
        return open(["General", "一般"]) && open(["Keyboard", "キーボード"])
    }
}

/// Register the probe words in the simulator's user dictionary. Run before the Kanaria keyboard is enabled
/// (so the words are typed with the standard keyboard)
final class LexiconSeedE2ETests: XCTestCase {
    func testAddTextReplacements() {
        continueAfterFailure = false
        let driver = SettingsDriver(self)
        guard driver.openKeyboardSettings() else { return }
        guard driver.open(["Text Replacement", "ユーザ辞書"]) else { return }
        driver.dump("ユーザ辞書の一覧（登録前）")
        for entry in LexiconProbeWords.entries {
            let add = driver.settings.buttons.matching(NSPredicate(format: "label IN %@", ["Add", "追加"])).firstMatch
            guard add.waitForExistence(timeout: 10) else {
                driver.dump("追加ボタンなし")
                return XCTFail("ユーザ辞書の追加ボタンが見つからない")
            }
            add.tap()
            let fields = driver.settings.textFields
            guard fields.firstMatch.waitForExistence(timeout: 10), fields.count >= 2 else {
                driver.dump("入力欄なし")
                return XCTFail("単語とよみの欄が見つからない（\(fields.count) 個）")
            }
            // The first field is the phrase (word), the second the shortcut (reading)
            driver.enter(entry.word, into: fields.element(boundBy: 0))
            driver.enter(entry.reading, into: fields.element(boundBy: 1))
            driver.dump("入力後-\(entry.reading)")
            let save = driver.settings.buttons.matching(NSPredicate(format: "label IN %@", ["Save", "保存"])).firstMatch
            guard save.waitForExistence(timeout: 5), save.isEnabled else {
                return XCTFail("保存ボタンが押せない（\(entry.word) / \(entry.reading)）")
            }
            save.tap()
            _ = add.waitForExistence(timeout: 10)
        }
        driver.dump("ユーザ辞書の一覧（登録後）")
        for entry in LexiconProbeWords.entries {
            let row = driver.settings.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@", entry.word)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "登録した「\(entry.word)」が一覧に出ない")
        }
    }
}

/// Turn on Full Access for the Kanaria keyboard in the Settings app (run after the keyboard is enabled)
final class LexiconFullAccessE2ETests: XCTestCase {
    func testTurnOnFullAccess() {
        continueAfterFailure = false
        let driver = SettingsDriver(self)
        guard driver.openKeyboardSettings() else { return }
        guard driver.open(["Keyboards", "キーボード"]) else { return }
        guard driver.open(["Kanaria"]) else { return }
        // The row is a large switch that contains the small switch itself; tap the small one
        guard driver.settings.switches.firstMatch.waitForExistence(timeout: 10) else {
            driver.dump("フルアクセスのスイッチなし")
            return XCTFail("フルアクセスのスイッチが見つからない")
        }
        let switches = driver.settings.switches.allElementsBoundByIndex
        let toggle = switches.first(where: { $0.frame.width < 100 }) ?? switches[0]
        if (toggle.value as? String) != "1" {
            toggle.tap()
            let allow = driver.settings.buttons.matching(NSPredicate(format: "label IN %@", ["Allow", "許可"])).firstMatch
            if allow.waitForExistence(timeout: 10) {
                allow.tap()
            }
        }
        driver.dump("フルアクセスの画面")
        XCTAssertEqual(toggle.value as? String, "1", "フルアクセスがオンにならない")
    }
}

/// Show the Kanaria keyboard and wait for the lexicon to be logged (the log is read by run-tests.sh)
final class KeyboardExtensionLexiconE2ETests: KeyboardExtensionE2ETestCase {
    func testShowKeyboardAndLogLexicon() {
        XCTAssertTrue(openOurKeyboard(), "Kanaria のキーボードが出ない")
        // The lexicon arrives asynchronously after the keyboard appears (the keyboard logs if it is still missing after 30 seconds)
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "レキシコンを待つ")], timeout: 35)
        attachScreen("keyboard")
    }
}
