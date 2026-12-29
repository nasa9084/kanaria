import UIKit
import XCTest

/// Goes back and forth between fields, a sheet and apps with the real keyboard, and checks every time that its keys are there,
/// are where they should be, and type (suite extension-e2e-switch). Full Access is on (FullAccessE2ETests runs first).
///
/// The bugs it is for: a keyboard that came back empty, one that kept the height of the field before,
/// and text left unconfirmed in a field that was replaced by what was typed after coming back
final class KeyboardExtensionSwitchE2ETests: KeyboardExtensionE2ETestCase {
    override func setUp() {
        super.setUp()
        app.terminate()
        app.launchArguments += ["-KanariaSwitchingFields"]
        app.launch()
    }

    /// The first of the fields with this keyboard decides where its keys belong
    private var places: [String: [String: CGRect]] = [:]

    private struct Place {
        let name: String
        let field: String
        /// Which keyboard is expected: its keys are at the same place in every field that has it.
        /// The row of syntax keys goes above the others, so it moves none of them
        let keyboard: String
        let key: String
        let types: String
    }

    private static let plain = Place(name: "ふつうの欄", field: "probe-plain", keyboard: "フリック", key: "flick-か", types: "か")
    private static let letters = Place(name: "英字の欄", field: "probe-letters", keyboard: "QWERTY", key: "key-k", types: "k")
    private static let markdown = Place(name: "Markdownの欄", field: "probe-markdown", keyboard: "フリック", key: "flick-か", types: "か")
    private static let sheet = Place(name: "シートの中の欄", field: "probe-in-sheet", keyboard: "フリック", key: "flick-か", types: "か")

    /// The text in the field. An empty field gives its placeholder as the value
    private func value(_ field: XCUIElement) -> String {
        let value = (field.value as? String) ?? ""
        return value == field.placeholderValue ? "" : value
    }

    /// The keyboard for this place is there, whole and where it belongs, and types into the field.
    /// `text` is what the field had before it was tapped: tapping the field being typed in makes iOS hide
    /// the unconfirmed text until the next key
    private func check(_ place: Place, _ when: String, text: String? = nil) {
        let name = "\(when)、\(place.name)"
        guard element(place.key).waitForExistence(timeout: 20) else {
            logKeyboardElements(name)
            attachScreen(name)
            return XCTFail("\(name): キーが出ない")
        }
        let expected = places[place.keyboard]
        var frames: [String: CGRect] = [:]
        // The keyboard may still be moving into place
        for _ in 0..<10 {
            frames = Dictionary(uniqueKeysWithValues: [place.key, "delete"].map { ($0, element($0).frame) })
            if let expected, isSame(frames, expected) { break }
            Thread.sleep(forTimeInterval: 0.5)
        }
        print("E2E-SWITCH \(name): \(frames.map { "\($0.key) \($0.value)" }.sorted().joined(separator: "、"))")
        if let expected {
            if !isSame(frames, expected) {
                attachScreen(name)
                XCTFail("\(name): キーの場所が違う（\(frames)、はじめは\(expected)）")
            }
        } else {
            places[place.keyboard] = frames
        }
        XCTAssertLessThanOrEqual(frames["delete"]?.maxY ?? .infinity, app.windows.firstMatch.frame.maxY, "\(name): 画面からはみ出す")

        let field = element(place.field)
        let before = text ?? value(field)
        element(place.key).tap()
        let typed = XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            // What was there stays: also text left unconfirmed when going to another field.
            // Not for the letters, where iOS selects the word when the field is tapped for the third time
            predicate: place.keyboard == "QWERTY"
                ? NSPredicate(format: "value != %@ AND value CONTAINS %@", before, place.types)
                : NSPredicate(format: "value == %@", before + place.types), object: field
        )], timeout: 20) == .completed
        print("E2E-SWITCH \(name): 「\(before)」→「\(value(field))」")
        if !typed {
            attachScreen("\(name)-文字")
            XCTFail("\(name): 「\(place.types)」が入らない（欄: \(before) → \(value(field))）")
        }
    }

    private func isSame(_ a: [String: CGRect], _ b: [String: CGRect]) -> Bool {
        a.allSatisfy { name, frame in
            guard let other = b[name] else { return false }
            return abs(frame.minX - other.minX) <= 1 && abs(frame.minY - other.minY) <= 1
                && abs(frame.width - other.width) <= 1 && abs(frame.height - other.height) <= 1
        }
    }

    private func go(to place: Place, _ when: String) {
        let field = element(place.field)
        guard field.waitForExistence(timeout: 20) else {
            attachScreen("\(when)-欄なし")
            return XCTFail("\(when)、\(place.name): 欄がない")
        }
        let text = value(field)
        field.tap()
        check(place, when, text: text)
    }

    private func start() -> Bool {
        guard openOurKeyboard() else { return false }
        go(to: Self.plain, "はじめ")
        return true
    }

    func testSwitchingFields() {
        guard start() else { return }
        for round in 1...4 {
            for place in [Self.letters, Self.plain, Self.markdown, Self.letters, Self.markdown, Self.plain] {
                go(to: place, "欄の切り替え\(round)回目")
            }
        }
    }

    func testOpeningASheet() {
        guard start() else { return }
        for round in 1...4 {
            // From the taller keyboard and from the ordinary one
            let from = round.isMultiple(of: 2) ? Self.plain : Self.markdown
            go(to: from, "シートを開く前\(round)回目")
            element("probe-sheet").tap()
            go(to: Self.sheet, "シート\(round)回目")
            element("probe-close-sheet").tap()
            XCTAssertTrue(element("probe-in-sheet").waitForNonExistence(timeout: 10), "シートが閉じない")
            go(to: from, "シートを閉じたあと\(round)回目")
        }
    }

    func testLeavingTheApp() {
        guard start() else { return }
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        for round in 1...4 {
            let place = round.isMultiple(of: 2) ? Self.plain : Self.markdown
            go(to: place, "アプリを離れる前\(round)回目")
            if round <= 2 {
                XCUIDevice.shared.press(.home)
            } else {
                settings.activate()
                _ = settings.wait(for: .runningForeground, timeout: 20)
            }
            Thread.sleep(forTimeInterval: 2)
            app.activate()
            _ = app.wait(for: .runningForeground, timeout: 20)
            // Going straight to another app, iOS deletes the unconfirmed text before the keyboard hears of it,
            // so what the field has now is what counts.
            // The field usually keeps the focus, and the keyboard comes back without a tap
            if element(place.key).waitForExistence(timeout: 5) {
                check(place, "アプリに戻ってそのまま\(round)回目")
            }
            go(to: place, "アプリに戻って欄を押す\(round)回目")
        }
    }

    /// What only works with Full Access: the button for the clipboard, and the log the app shows
    func testFullAccess() {
        UIPasteboard.general.string = "クリップボードの文字"
        guard start() else { return }
        // Commits what start() typed: the button shows when there are no candidates
        let enter = app.buttons["確定"]
        if enter.waitForExistence(timeout: 10) { enter.tap() }
        let button = element("candidate-clipboard")
        if !button.waitForExistence(timeout: 20) {
            logKeyboardElements("クリップボード")
            attachScreen("clipboard")
            XCTFail("クリップボードのボタンが出ない")
        }
    }
}
