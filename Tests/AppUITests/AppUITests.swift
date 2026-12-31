import XCTest

/// The base for tests that operate Kanaria's own screens. On every launch, data saved by the previous test is erased
class AppUITestCase: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// keepData: keep what was saved by the previous launch (to check that it was saved)
    func launch(_ capsulet: String, keepData: Bool = false, environment: [String: String] = [:]) {
        app.launchEnvironment = environment
        app.launchEnvironment["CAPSULET"] = capsulet
        app.launchEnvironment["KEEP_DATA"] = keepData ? "1" : "0"
        // Launching while an instance of the same app (or the keyboard UI tests' app, which the keyboard UI tests
        // leave running and which run in the same xcodebuild for the smoke suite) is still exiting sometimes hung
        // in launch() until it failed with "does not have a process ID". Wait until they have exited first
        for leftover in [app!, XCUIApplication(bundleIdentifier: Self.keyboardTestHost)] {
            terminateAndWait(leftover)
        }
        app.launch()
        // Bounded retry of the launch step only: if the app does not come to the foreground, launch it once more
        if !app.wait(for: .runningForeground, timeout: 30) {
            terminateAndWait(app)
            app.launch()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "テスト用アプリが前面に出ない")
        }
    }

    func relaunch(_ capsulet: String, environment: [String: String] = [:]) {
        // launch() terminates the running app and waits until it has exited
        launch(capsulet, keepData: true, environment: environment)
    }

    private static let keyboardTestHost = "tech.web-apps.kanaria.tests.KeyboardTestHost"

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

    /// Scroll the screen up until it appears (the settings screen is tall)
    func scrollTo(_ target: XCUIElement) {
        var swiped = false
        for _ in 0..<8 where !(target.exists && target.isHittable) {
            // One swipe can fling it from below the screen to above it. More swipes would only take it further away
            if swiped, isAboveList(target) { break }
            app.swipeUp()
            swiped = true
        }
        guard swiped else { return }
        // A tap while the list is still gliding only stops it, so let it settle first
        Thread.sleep(forTimeInterval: 1)
        // An element above the screen can still be reported as hittable, and the tap then lands on the status bar,
        // which scrolls the list to the top. Drag the list back (without flinging it) until the target is in the middle
        for _ in 0..<4 where isAboveList(target) {
            let distance = min(app.frame.midY - target.frame.midY, app.frame.height * 0.6)
            dragList(from: 0.25, by: distance)
        }
    }

    /// Whether it went off the top of the list (under the navigation bar or above the screen)
    private func isAboveList(_ target: XCUIElement) -> Bool {
        guard target.exists, !target.frame.isEmpty else { return false }
        let bar = app.navigationBars.firstMatch
        return target.frame.midY < (bar.exists ? bar.frame.maxY : app.frame.minY)
    }

    /// Drag the list and hold at the end, so that it does not glide on
    private func dragList(from startY: CGFloat, by distance: CGFloat) {
        // From the margin beside the rows, so that no control takes the drag
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: startY))
        start.press(
            forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)),
            withVelocity: .slow, thenHoldForDuration: 0.3
        )
    }

    /// Scroll back up until it appears
    func scrollBackTo(_ target: XCUIElement) {
        var swiped = false
        for _ in 0..<8 where !(target.exists && target.isHittable) {
            app.swipeDown()
            swiped = true
        }
        if swiped { Thread.sleep(forTimeInterval: 1) }
    }

    /// After scrollTo, the target can be at the very bottom of the screen, where a drag on it does not arrive and the rows
    /// below it are not on screen. Drag the list (without flinging it) so that the target is in the upper half
    func liftFromBottom(_ target: XCUIElement) {
        let distance = target.frame.midY - app.frame.midY
        guard distance > 0 else { return }
        dragList(from: 0.8, by: -distance)
    }

    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    func text(containing text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func assertExists(_ element: XCUIElement, _ message: String, timeout: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message, file: file, line: line)
    }

    func assertGone(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 15), .completed, message, file: file, line: line)
    }

    /// Turn a switch on or off. A tap in the middle of its row does nothing
    func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    /// Swipe a row left to delete it (the button's name depends on the device language)
    func swipeToDelete(_ row: XCUIElement) {
        row.swipeLeft()
        let button = app.buttons.matching(NSPredicate(format: "label IN %@", ["Delete", "削除"])).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 15), "削除ボタンが出ない")
        button.tap()
    }
}

/// The entry point for carrying over to another app (exporting and importing data)
final class DataTransferUITests: AppUITestCase {
    func testKeyboardScreenShowsDataTransferSection() {
        launch("keyboard")
        assertExists(app.buttons["定型文"], "キーボードの画面が出ない")
        let header = app.staticTexts["データの引き継ぎ"]
        // It is near the bottom of the screen, so scroll until it appears
        for _ in 0..<6 where !(header.exists && header.isHittable) {
            app.swipeUp()
        }
        assertExists(header, "「データの引き継ぎ」の欄が出ない")
        // Rows below the bottom of the screen do not exist yet
        liftFromBottom(header)
        assertExists(app.buttons["データを書き出す"], "書き出しがない")
        assertExists(app.buttons["データを読み込む"], "読み込みがない")
    }

    /// Through the system's file screens: write a file out, start over with nothing saved, and read the file in
    func testExportedFileCanBeReadIn() {
        launch("keyboard", environment: ["SNIPPETS": "引き継ぎの確認"])
        let halfWidth = app.switches["half-width-katakana"].firstMatch
        scrollTo(halfWidth)
        XCTAssertEqual(halfWidth.value as? String, "1", "半角カタカナが、はじめからオフになっている")
        flip(halfWidth)
        XCTAssertEqual(halfWidth.value as? String, "0", "半角カタカナをオフにできない")
        let export = app.buttons["データを書き出す"]
        scrollTo(export)
        // The result comes below the buttons, and a row below the bottom of the screen does not exist yet
        liftFromBottom(export)
        export.tap()
        tapInFiles(["保存", "Save", "移動", "Move"], "ファイルの保存先を選ぶ画面")
        // Only when an earlier run on the same simulator left its file there
        let replace = app.buttons.matching(NSPredicate(format: "label IN %@", ["置き換える", "Replace"])).firstMatch
        if replace.waitForExistence(timeout: 3) { replace.tap() }
        assertExists(text(containing: "書き出しました"), "書き出せない", timeout: 30)

        launch("keyboard")
        scrollTo(halfWidth)
        XCTAssertEqual(halfWidth.value as? String, "1", "前の設定が残っている")
        let load = app.buttons["データを読み込む"]
        scrollTo(load)
        liftFromBottom(load)
        load.tap()
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "kanaria-keyboard-")).firstMatch
        if !file.waitForExistence(timeout: 30) {
            attachScreen("ファイルを選ぶ画面")
            XCTFail("書き出したファイルが出ない")
        }
        file.tap()
        let confirm = app.alerts.buttons["読み込む"]
        if !confirm.waitForExistence(timeout: 5) {
            // The file is only selected so far
            tapInFiles(["開く", "Open"], "ファイルを選ぶ画面")
        }
        assertExists(confirm, "読み込む前の確認が出ない")
        confirm.tap()
        assertExists(text(containing: "読み込みました（定型文 1件"), "定型文が読み込まれない")
        scrollBackTo(halfWidth)
        XCTAssertEqual(halfWidth.value as? String, "0", "設定が読み込まれない")
    }

    /// Press a button of the system's file screen. Its name depends on the simulator's language
    private func tapInFiles(_ labels: [String], _ screen: String) {
        let button = app.buttons.matching(NSPredicate(format: "label IN %@", labels)).firstMatch
        if !button.waitForExistence(timeout: 30) {
            attachScreen(screen)
            XCTFail("\(screen)に\(labels[0])ボタンが出ない")
        }
        button.tap()
    }

    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(string: app.debugDescription)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        print("\(name):\n\(app.debugDescription)")
    }
}

/// Choosing the conversion engine, with the settings only some engines have
final class ConversionEngineUITests: AppUITestCase {
    private var picker: XCUIElement { element("conversion-engine") }

    private func choose(_ name: String, from picker: XCUIElement) {
        scrollTo(picker)
        picker.tap()
        let choice = app.buttons[name].firstMatch
        assertExists(choice, "選択肢に\(name)がない")
        choice.tap()
    }

    func testEngineAndItsSettingsAreSaved() {
        launch("keyboard")
        let (zenzai, model, toggleTable) = (app.switches["zenzai"].firstMatch, element("zenzai-model"), app.switches["engine-option-mozcToggleTable"].firstMatch)

        // It has neither Zenzai nor settings of its own
        choose("Syrinx", from: picker)
        assertGone(zenzai, "SyrinxなのにZenzaiの設定が出ている")
        XCTAssertFalse(toggleTable.exists, "SyrinxなのにMozcの設定が出ている")

        choose("Mozc", from: picker)
        scrollTo(zenzai)
        assertExists(zenzai, "Zenzaiの設定が出ない")
        XCTAssertFalse(model.exists, "Zenzaiがオフなのにモデルの設定が出ている")
        flip(zenzai)
        choose("軽さ優先", from: model)
        scrollTo(toggleTable)
        assertExists(toggleTable, "Mozcの設定が出ない")
        flip(toggleTable)

        relaunch("keyboard")
        scrollTo(picker)
        XCTAssertTrue(shows("Mozc", picker), "変換エンジンが保存されていない: \(picker.debugDescription)")
        scrollTo(model)
        XCTAssertTrue(shows("軽さ優先", model), "Zenzaiのモデルが保存されていない: \(model.debugDescription)")
        scrollTo(toggleTable)
        XCTAssertEqual(toggleTable.value as? String, "1", "Mozcの設定が保存されていない")
    }

    /// Whether a picker shows this choice (as its value or in its label, depending on the version of iOS)
    private func shows(_ choice: String, _ picker: XCUIElement) -> Bool {
        picker.label.contains(choice) || (picker.value as? String)?.contains(choice) == true
            || picker.staticTexts[choice].exists || picker.buttons.matching(NSPredicate(format: "label CONTAINS %@", choice)).firstMatch.exists
    }
}

/// The keyboard's settings, snippets, and log screen
final class KeyboardSettingsUITests: AppUITestCase {
    func testSettingsAreSaved() {
        // The settings for the outer and the wide screen are only shown on an iPhone that folds
        let duo = ["DEVICE_MODEL": "iPhone19,4"]
        launch("keyboard", environment: duo)
        let flickLeft = element("wide-alignment-flick-leading")
        let qwertyStretch = element("wide-alignment-qwerty-stretch")
        // Tap each row while it is on screen (rows scrolled out of view leave the accessibility tree).
        // The screen only scrolls down here, so check things in their order on screen

        // The outer screen of the iPhone Duo, above the wide screens: the width slider appears once a keyboard is narrowed
        let outerRight = element("outer-alignment-flick-trailing")
        scrollTo(outerRight)
        assertExists(outerRight, "外側の画面での位置が出ない")
        outerRight.tap()
        XCTAssertTrue(outerRight.isSelected, "押した図が選ばれていない")
        let outerWidth = element("outer-width-flick")
        scrollTo(outerWidth)
        assertExists(outerWidth, "幅のスライダーが出ない")
        // At full width the slider is not shown
        let outerStretch = element("outer-alignment-flick-stretch")
        scrollBackTo(outerStretch)
        outerStretch.tap()
        assertGone(outerWidth, "全幅なのに幅のスライダーが出ている")
        // Nor is the explanation of the width
        let description = text(containing: "400pt")
        scrollBackTo(text(containing: "外側の画面での位置と幅"))
        XCTAssertFalse(description.exists, "全幅なのに幅の説明が出ている")
        scrollTo(outerRight)
        outerRight.tap()
        scrollTo(outerWidth)
        assertExists(outerWidth, "狭めたのに幅のスライダーが出ない")
        // The explanation is under the section's title, above the pictures
        scrollBackTo(description)
        assertExists(description, "狭めたのに幅の説明が出ない")
        XCTAssertLessThan(description.frame.maxY, outerStretch.frame.minY, "説明が設定より上にない")

        // Two rows of positions: flick and QWERTY (pictures of the keyboard on a wide screen)
        scrollTo(flickLeft)
        assertExists(flickLeft, "広い画面での位置が出ない")
        flickLeft.tap()
        XCTAssertTrue(flickLeft.isSelected, "押した図が選ばれていない")
        // Narrowed: the width. On both sides: the space between them instead
        let (wideWidth, sideGap) = (element("wide-width-flick"), element("side-gap-flick"))
        scrollTo(wideWidth)
        assertExists(wideWidth, "広い画面の幅のスライダーが出ない")
        XCTAssertFalse(sideGap.exists, "片側に寄せているのに間隔のスライダーが出ている")
        let flickBoth = element("wide-alignment-flick-both")
        scrollBackTo(flickBoth)
        flickBoth.tap()
        assertGone(wideWidth, "両側なのに幅のスライダーが出ている")
        scrollTo(sideGap)
        assertExists(sideGap, "間隔のスライダーが出ない")
        // The candidates beside the keys: the width again, and whether the candidates are as wide
        let (candidatesRight, matches) = (element("wide-alignment-flick-candidatesRight"), element("candidates-match-key-width"))
        XCTAssertFalse(matches.exists, "候補が横にないのに、幅をそろえる設定が出ている")
        scrollBackTo(candidatesRight)
        candidatesRight.tap()
        scrollTo(wideWidth)
        assertExists(wideWidth, "候補を横に置いたのに、幅のスライダーが出ない")
        scrollTo(matches)
        assertExists(matches, "候補の幅をそろえる設定が出ない")
        scrollBackTo(flickLeft)
        flickLeft.tap()

        scrollTo(qwertyStretch)
        assertExists(qwertyStretch, "QWERTY の位置が出ない")
        qwertyStretch.tap()


        relaunch("keyboard", environment: duo)
        assertExists(app.buttons["定型文"], "設定の画面が出ない")
        scrollTo(element("outer-alignment-flick-trailing"))
        XCTAssertTrue(element("outer-alignment-flick-trailing").isSelected, "外側の画面での位置が保存されていない")
        scrollTo(element("wide-alignment-flick-leading"))
        // Still there after relaunching (flick: left, QWERTY: full width)
        XCTAssertTrue(element("wide-alignment-flick-leading").isSelected, "広い画面での位置が保存されていない")
        XCTAssertFalse(element("wide-alignment-flick-stretch").isSelected)
        scrollTo(element("wide-alignment-qwerty-stretch"))
        XCTAssertTrue(element("wide-alignment-qwerty-stretch").isSelected, "QWERTY の位置が保存されていない")
    }

    /// On an iPhone that does not fold, the settings for the outer and the wide screen are not shown, and the ones around them stay
    func testFoldingScreenSettingsAreHiddenOnOtherModels() {
        launch("keyboard", environment: ["DEVICE_MODEL": "iPhone19,2"])
        let numberRow = element("qwerty-number-row")
        // They would come between the themes and the row of numbers. Look at every stop on the way
        let folding = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@", "outer-", "wide-alignment-")).firstMatch
        for _ in 0..<10 where !(numberRow.exists && numberRow.isHittable) {
            XCTAssertFalse(folding.exists, "折りたたみでない機種なのに、Duoの画面の設定が出ている")
            app.swipeUp(velocity: .slow)
        }
        assertExists(numberRow, "数字の段の設定が出ない")
        XCTAssertFalse(folding.exists, "折りたたみでない機種なのに、Duoの画面の設定が出ている")
    }

    /// Themes: seen before buying, with the purchase on the same screen; once bought, made and kept
    func testThemes() {
        launch("keyboard")
        openThemes()
        let note = text(containing: "購入が必要です")
        // Under the title of the set, above the themes
        scrollBackTo(note)
        assertExists(note, "購入前なのに、見本だと書いていない")
        // Each set has its own button, in the order of the screen
        for identifier in ["purchase-winterThemes", "purchase-customThemes", "purchase-restore", "commerce-disclosure"] {
            let button = element(identifier)
            scrollTo(button)
            assertExists(button, "購入のボタンが出ない: \(identifier)")
        }
        // Not bought: chosen only while the screen is open
        reopenThemes()
        assertExists(element("theme-standard"), "着せ替えの画面が出ない")
        XCTAssertTrue(element("theme-standard").isSelected, "購入していないのに、画面を離れても標準に戻らない")
        assertExists(element("theme-preview"), "標準の見本が出ない")
        // The user's own theme can be made, and the screen says that using it has to be bought
        let addLocked = element("theme-add")
        scrollTo(addLocked)
        addLocked.tap()
        assertExists(element("theme-editor-locked"), "着せ替えの編集の画面に、購入が必要だと書いていない")
        assertExists(element("purchase-customThemes"), "着せ替えの編集の画面に、購入のボタンが出ない")

        launch("keyboard", environment: ["UNLOCKED": "1"])
        openThemes()
        let usable = text(containing: "まわりのグレー")
        scrollBackTo(usable)
        assertExists(usable, "選んだ着せ替えの説明が出ない")
        XCTAssertFalse(text(containing: "購入が必要です").exists, "購入済みなのに、購入が必要だと書いてある")
        XCTAssertFalse(element("purchase-springThemes").exists, "購入済みなのに購入のボタンが出ている")
        reopenThemes()
        let sakura = element("theme-sakura")
        scrollTo(sakura)
        assertExists(sakura, "着せ替えの画面が出ない")
        XCTAssertTrue(sakura.isSelected, "購入済みなのに、画面を離れると選んだ着せ替えが戻ってしまう")
        let add = element("theme-add")
        scrollTo(add)
        add.tap()
        assertExists(element("theme-name"), "着せ替えの編集の画面が出ない")
        XCTAssertFalse(element("theme-editor-locked").exists, "購入済みなのに、購入が必要だと書いてある")
        let separateDark = element("theme-separate-dark")
        scrollTo(separateDark)
        assertExists(separateDark, "ダークモードの色の設定が出ない")

        relaunch("keyboard", environment: ["UNLOCKED": "1"])
        let link = element("themes")
        scrollTo(link)
        link.tap()
        let custom = element("theme-custom")
        assertExists(custom, "作った着せ替えが保存されていない")
        // The screen scrolls to the chosen theme by itself just after it opens. While it does, asking whether the row can be
        // tapped can fail the test ("Activation point invalid"), so let it finish first
        Thread.sleep(forTimeInterval: 2)
        scrollTo(custom)
        XCTAssertTrue(custom.isSelected, "作った着せ替えが選ばれていない")

        // Back to the standard colors: only they have the accent color setting
        let standard = element("theme-standard")
        scrollBackTo(standard)
        let accent = element("accent-color")
        XCTAssertFalse(accent.exists, "着せ替えを使っているのに、アクセントカラーの設定が出ている")
        standard.tap()
        scrollTo(accent)
        assertExists(accent, "標準に戻しても、アクセントカラーの設定が出ない")
    }

    private func openThemes() {
        let link = element("themes")
        scrollTo(link)
        link.tap()
        // The color Picker shows its choices differently depending on the iOS version and cannot be operated reliably,
        // so how it is saved is checked in a unit test (SharedKeyboardSettingsTests). Here we only check that it appears
        let accent = element("accent-color")
        scrollTo(accent)
        assertExists(accent, "標準なのに、アクセントカラーの設定が出ない")
        let sakura = element("theme-sakura")
        scrollTo(sakura)
        assertExists(sakura, "着せ替えの画面が出ない")
        sakura.tap()
        XCTAssertTrue(sakura.isSelected, "押した着せ替えが選ばれていない")
        // The picture has moved from the standard colors to below the theme
        let preview = element("theme-preview")
        assertExists(preview, "見本が出ない")
        // Let the picture above close and the screen settle
        Thread.sleep(forTimeInterval: 1)
        XCTAssertGreaterThan(preview.frame.minY, sakura.frame.minY, "見本が、選んだ着せ替えの下に出ていない")
        XCTAssertTrue(preview.label.contains("桜"), "見本が選んだ着せ替えになっていない")
    }

    private func goBack() {
        // On the foldable's outer screen the button is not in the navigation bar, but in a toolbar at the side
        let back = app.buttons["BackButton"]
        assertExists(back, "戻るボタンが出ない")
        back.tap()
    }

    private func reopenThemes() {
        goBack()
        assertExists(app.navigationBars["キーボード"], "設定の画面に戻らない")
        // The rows can have moved while away, and the link can be under the bar or above the screen, where a tap misses it.
        // Look for it from the top again
        for _ in 0..<3 { app.swipeDown() }
        let link = element("themes")
        scrollTo(link)
        assertExists(link, "着せ替えの行が出ない")
        link.tap()
    }

    /// Flick sensitivity: the slider for all keys, and a key's own setting chosen in the picture of the keyboard
    func testFlickSensitivitySettings() {
        launch("keyboard")
        let slider = app.sliders["flick-distance"]
        scrollTo(slider)
        assertExists(slider, "フリックの感度のスライダーが出ない")
        liftFromBottom(slider)
        slider.adjust(toNormalizedSliderPosition: 1)
        assertExists(element("flick-distance-reset"), "鈍くしたのに「ふつうに戻す」が出ない")

        let keysLink = element("flick-distance-keys")
        scrollTo(keysLink)
        keysLink.tap()
        let keyA = element("flick-key-kana/あ")
        assertExists(keyA, "キーの絵が出ない")
        XCTAssertFalse(element("flick-key-distance").exists, "キーを選ぶ前からスライダーが出ている")
        keyA.tap()
        let keySlider = app.sliders["flick-key-distance"]
        assertExists(keySlider, "キーを選んでもスライダーが出ない")
        keySlider.adjust(toNormalizedSliderPosition: 0)
        assertExists(element("flick-key-reset"), "変えたキーに「すべてのキーの設定に戻す」が出ない")
        XCTAssertEqual(keyA.value as? String, "変更あり")

        // The delete key (line-delete flick) is in the picture too, and stays chosen on another page
        element("flick-key-delete").tap()
        assertExists(text(containing: "削除キー（行頭・行末まで消す）"), "削除キーを選んでもスライダーが出ない")
        app.segmentedControls["flick-keys-page"].buttons["QWERTY"].tap()
        assertExists(element("flick-key-qwerty/q"), "QWERTY のキーが出ない")
        XCTAssertTrue(app.sliders["flick-key-distance"].exists, "ページを変えたら削除キーの選択が外れた")

        relaunch("keyboard")
        scrollTo(element("flick-distance-keys"))
        XCTAssertTrue(
            app.staticTexts["1個"].exists || element("flick-distance-keys").label.contains("1個"),
            "キーごとの感度が保存されていない"
        )
        // It is above the row scrolled to, which can leave it off the screen (and out of the accessibility tree)
        let reset = element("flick-distance-reset")
        scrollBackTo(reset)
        XCTAssertTrue(reset.exists, "すべてのキーの感度が保存されていない")
    }

    /// Arranging the function keys: swap two keys, exchange the sides, and put them back
    func testFunctionKeyLayout() {
        launch("keyboard")
        let link = element("function-key-layout")
        scrollTo(link)
        link.tap()
        let boards = app.segmentedControls["function-key-board"]
        assertExists(boards, "機能キーの画面が出ない")
        boards.buttons["QWERTY"].tap()
        let globe = element("function-key-globe")
        let numbers = element("function-key-switch")
        assertExists(globe, "キーの絵が出ない")
        XCTAssertLessThan(numbers.frame.minX, globe.frame.minX)
        numbers.tap()
        globe.tap()
        XCTAssertLessThan(globe.frame.minX, numbers.frame.minX)

        // Only the chosen keyboard changes
        boards.buttons["フリック"].tap()
        let delete = element("function-key-delete")
        assertExists(delete, "フリックの絵が出ない")
        XCTAssertFalse(element("function-key-reset").exists)
        let mirror = element("function-key-mirror")
        scrollTo(mirror)
        mirror.tap()
        XCTAssertLessThan(delete.frame.minX, element("function-key-dismiss").frame.minX)

        relaunch("keyboard")
        scrollTo(link)
        XCTAssertTrue(app.staticTexts["変更あり"].exists || link.label.contains("変更あり"), "場所が保存されていない")
        link.tap()
        assertExists(delete, "フリックの絵が出ない")
        XCTAssertLessThan(delete.frame.minX, element("function-key-dismiss").frame.minX)
        let reset = element("function-key-reset")
        scrollTo(reset)
        reset.tap()
        assertGone(reset, "標準の場所に戻らない")
        XCTAssertGreaterThan(delete.frame.minX, element("function-key-dismiss").frame.minX)
    }

    /// Arranging the symbols: swap two keys across the pages, add a flick, and put everything back
    func testSymbolLayout() {
        launch("keyboard")
        let link = element("symbol-layout")
        scrollTo(link)
        link.tap()
        let minus = element("symbol-key-0-1-0")
        assertExists(minus, "キーの絵が出ない")
        minus.tap()

        // Swap "-" with "+" on the other page
        let swap = element("symbol-swap")
        scrollTo(swap)
        swap.tap()
        let pages = app.segmentedControls["symbol-page"]
        scrollBackTo(pages)
        pages.buttons["#+="].tap()
        let plus = element("symbol-key-1-0-8")
        assertExists(plus, "もう一方のページのキーが出ない")
        plus.tap()
        XCTAssertEqual(plus.label, "-")

        // The moved key is chosen: add a symbol to its up flick
        let up = element("symbol-direction-2")
        scrollTo(up)
        up.tap()
        let choice = element("symbol-choice-/")
        scrollTo(choice)
        choice.tap()
        // Reaching the symbol can scroll the direction out of view (and out of the accessibility tree)
        scrollBackTo(up)
        XCTAssertEqual(up.value as? String, "/")

        relaunch("keyboard")
        scrollTo(link)
        XCTAssertTrue(app.staticTexts["2個変更"].exists || link.label.contains("2個変更"), "並びが保存されていない")
        link.tap()
        assertExists(minus, "キーの絵が出ない")
        XCTAssertEqual(minus.label, "+")

        let resetAll = element("symbol-reset-all")
        scrollTo(resetAll)
        resetAll.tap()
        let confirm = element("symbol-reset-all-confirm")
        assertExists(confirm, "戻す前の確認が出ない")
        confirm.tap()
        assertGone(resetAll, "標準の並びに戻らない")
        XCTAssertEqual(minus.label, "-")
    }

    /// Choosing the symbols of the flicks: a kana key's symbol, a QWERTY letter's, and everything back
    func testFlickSymbols() {
        launch("keyboard")
        let link = element("flick-symbols")
        scrollTo(link)
        link.tap()
        let ya = element("flick-symbol-key-や")
        assertExists(ya, "キーの絵が出ない")
        XCTAssertFalse(element("flick-symbol-key-あ").isEnabled, "かなだけのキーは選べない")
        ya.tap()
        // The first direction that can be changed (left) is chosen; the kana on the others cannot be
        let left = element("flick-symbol-direction-1")
        scrollTo(left)
        XCTAssertFalse(element("flick-symbol-direction-2").isEnabled)
        let choice = element("flick-symbol-choice-（")
        scrollTo(choice)
        choice.tap()
        scrollBackTo(left)
        XCTAssertEqual(left.value as? String, "（")

        let pages = app.segmentedControls["flick-symbols-page"]
        scrollBackTo(pages)
        // The tap of a key of symbols on the English page
        pages.buttons["英字"].tap()
        let period = element("flick-symbol-key-.")
        assertExists(period, "英字の絵が出ない")
        XCTAssertFalse(element("flick-symbol-key-a").isEnabled, "英字だけのキーは選べない")
        period.tap()
        let semicolon = element("flick-symbol-choice-;")
        scrollTo(semicolon)
        semicolon.tap()
        scrollBackTo(pages)

        pages.buttons["QWERTY"].tap()
        let q = element("flick-symbol-key-q")
        assertExists(q, "QWERTYの絵が出ない")
        q.tap()
        let digit = element("flick-symbol-choice-1")
        scrollTo(digit)
        digit.tap()

        relaunch("keyboard")
        scrollTo(link)
        XCTAssertTrue(app.staticTexts["3個変更"].exists || link.label.contains("3個変更"), "記号が保存されていない")
        link.tap()
        assertExists(ya, "キーの絵が出ない")
        XCTAssertEqual(ya.value as? String, "変更あり")
        let resetAll = element("flick-symbols-reset-all")
        scrollTo(resetAll)
        resetAll.tap()
        let confirm = element("flick-symbols-reset-all-confirm")
        assertExists(confirm, "戻す前の確認が出ない")
        confirm.tap()
        assertGone(resetAll, "標準に戻らない")
    }

    func testSnippetCrud() {
        launch("keyboard")
        app.buttons["定型文"].tap()
        assertExists(text(containing: "定型文がありません"), "空のときの案内が出ない")
        app.buttons["追加"].tap()
        let editor = app.textViews.firstMatch
        assertExists(editor, "定型文の入力欄が出ない")
        editor.typeText("Hello snippet")
        app.buttons["保存"].tap()
        let row = app.buttons["Hello snippet"]
        assertExists(row, "追加した定型文が出ない")

        // Edit
        row.tap()
        assertExists(app.textViews.firstMatch, "編集の入力欄が出ない")
        app.textViews.firstMatch.typeText(" again")
        app.buttons["保存"].tap()
        let edited = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "again")).firstMatch
        assertExists(edited, "編集した定型文が出ない")

        // Still there after relaunching (the keyboard reads what is saved here)
        relaunch("keyboard")
        app.buttons["定型文"].tap()
        assertExists(edited, "定型文が保存されていない")
        swipeToDelete(edited)
        assertExists(text(containing: "定型文がありません"), "削除できない")
    }

    func testSnippetCategory() {
        launch("keyboard")
        app.buttons["定型文"].tap()
        app.buttons["追加"].tap()
        assertExists(app.textViews.firstMatch, "定型文の入力欄が出ない")
        app.textViews.firstMatch.typeText("Hello")
        element("snippet-category").tap()
        let new = app.buttons["新しいカテゴリ…"]
        assertExists(new, "カテゴリの選択肢が出ない")
        new.tap()
        let name = element("snippet-new-category")
        assertExists(name, "カテゴリ名の欄が出ない")
        XCTAssertFalse(app.buttons["保存"].isEnabled, "名前のないカテゴリで保存できる")
        name.tap()
        name.typeText("Work")
        app.buttons["保存"].tap()
        assertExists(app.buttons["Hello"], "追加した定型文が出ない")
        assertExists(app.staticTexts["Work"], "カテゴリの見出しが出ない")

        // Still there after relaunching, and gone with its last snippet
        relaunch("keyboard")
        app.buttons["定型文"].tap()
        assertExists(app.staticTexts["Work"], "カテゴリが保存されていない")
        swipeToDelete(app.buttons["Hello"])
        assertGone(app.staticTexts["Work"], "空のカテゴリが残る")
    }

    func testEmptySnippetCannotBeSaved() {
        launch("keyboard")
        app.buttons["定型文"].tap()
        app.buttons["追加"].tap()
        assertExists(app.buttons["保存"], "保存ボタンが出ない")
        XCTAssertFalse(app.buttons["保存"].isEnabled)
        app.buttons["キャンセル"].tap()
        assertExists(text(containing: "定型文がありません"), "キャンセルで戻らない")
    }

    func testKeyboardLogShowsAndClears() {
        launch("keyboard", environment: ["LOG_LINES": "テストの1行目|⚠️ テストの警告"])
        // The log link is the last row of the settings screen
        let link = element("keyboard-log")
        assertExists(app.navigationBars.firstMatch, "キーボードの画面が出ない")
        scrollTo(link)
        assertExists(link, "「キーボードのログ」が出ない")
        link.tap()
        assertExists(text(containing: "テストの1行目"), "ログが出ない")
        assertExists(text(containing: "テストの警告"), "ログが出ない")
        app.buttons["消去"].firstMatch.tap()
        // The confirmation appears as an action sheet or (on newer iOS) a popover
        let sheetButton = app.sheets.buttons["消去"]
        if sheetButton.waitForExistence(timeout: 3) {
            sheetButton.tap()
        } else {
            let buttons = app.buttons.matching(NSPredicate(format: "label == %@", "消去"))
            XCTAssertGreaterThan(buttons.count, 1, "消去の確認が出ない")
            buttons.element(boundBy: buttons.count - 1).tap()
        }
        assertExists(text(containing: "記録はまだありません"), "ログが消えない")
    }
}

/// The user's own names for emoji
final class EmojiAliasUITests: AppUITestCase {
    private func openAliases() {
        let link = element("emoji-aliases")
        assertExists(app.navigationBars.firstMatch, "キーボードの画面が出ない")
        scrollTo(link)
        assertExists(link, "「絵文字の別名」が出ない")
        link.tap()
        assertExists(app.navigationBars["絵文字の別名"], "絵文字の別名の画面が開かない")
    }

    func testAddEditAndDelete() {
        launch("keyboard", environment: ["EMOJI_ALIASES": "ryokai=🫡"])
        openAliases()
        element("emoji-alias-add").tap()
        let emoji = app.textFields["emoji-alias-emoji"]
        assertExists(emoji, "絵文字の入力欄が出ない")
        emoji.tap()
        emoji.typeText("👌")
        let name = app.textFields["emoji-alias-name"]
        name.tap()
        name.typeText("1ok")
        element("emoji-alias-save").tap()
        assertExists(element("emoji-alias-error"), "使えない別名が知らされない")
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "ok")
        element("emoji-alias-save").tap()
        let added = element("emoji-alias-row-1")
        assertExists(added, "追加した別名が出ない")
        XCTAssertTrue(added.label.contains("👌") && added.label.contains(":ok"), "別名が違う: \(added.label)")
        // Editing starts from what is saved
        added.tap()
        assertExists(name, "編集の画面が出ない")
        XCTAssertEqual(name.value as? String, "ok")
        app.buttons["キャンセル"].tap()
        // Still there after relaunching (the keyboard reads what is saved here)
        relaunch("keyboard")
        openAliases()
        assertExists(element("emoji-alias-row-1"), "別名が保存されていない")
        swipeToDelete(element("emoji-alias-row-0"))
        assertGone(element("emoji-alias-row-1"), "別名が消えない")
        XCTAssertTrue(element("emoji-alias-row-0").label.contains(":ok"), "違う別名が消えた")
    }
}

/// The user dictionary (registering words) and the operation to clear conversion learning
final class UserDictionaryUITests: AppUITestCase {
    /// Open "Register words" from the settings screen
    private func openDictionary() {
        let link = element("user-dictionary")
        // Rows below the fold are not in the accessibility tree yet, so scroll first and then wait
        assertExists(app.navigationBars.firstMatch, "キーボードの画面が出ない")
        scrollTo(link)
        assertExists(link, "「単語の登録」が出ない")
        link.tap()
        assertExists(app.navigationBars["単語の登録"], "単語の登録の画面が開かない")
    }

    private func launchDictionary(words: String? = nil) {
        launch("keyboard", environment: words.map { ["USER_DICTIONARY": $0] } ?? [:])
        openDictionary()
    }

    private func row(_ index: Int) -> XCUIElement {
        element("user-dictionary-row-\(index)")
    }

    private func emptyMessage() -> XCUIElement {
        text(containing: "登録した単語はありません")
    }

    /// Erase everything in the text field and enter new text
    private func replaceText(_ field: XCUIElement, with newText: String) {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + newText)
    }

    private func fill(word: String, reading: String) {
        let wordField = app.textFields["user-dictionary-word"]
        assertExists(wordField, "単語の入力欄が出ない")
        wordField.tap()
        wordField.typeText(word)
        let readingField = app.textFields["user-dictionary-reading"]
        readingField.tap()
        readingField.typeText(reading)
    }

    func testAddWordIsSavedAndShown() {
        launchDictionary()
        assertExists(emptyMessage(), "空のときの案内が出ない")
        element("user-dictionary-add").tap()
        assertExists(app.navigationBars["単語を追加"], "追加の画面が出ない")
        // It cannot be saved when nothing is entered
        XCTAssertFalse(element("user-dictionary-save").isEnabled)
        fill(word: "Sapporo", reading: "さっぽろ")
        XCTAssertTrue(element("user-dictionary-save").isEnabled)
        element("user-dictionary-save").tap()
        assertExists(row(0), "追加した単語が出ない")
        XCTAssertTrue(row(0).label.contains("Sapporo"), "単語が違う: \(row(0).label)")
        XCTAssertTrue(row(0).label.contains("さっぽろ"), "よみが違う: \(row(0).label)")
        assertGone(emptyMessage(), "空の案内が消えない")
        // Still there after relaunching (the keyboard reads what is saved here)
        relaunch("keyboard")
        openDictionary()
        assertExists(row(0), "単語が保存されていない")
        XCTAssertTrue(row(0).label.contains("Sapporo"))
    }

    func testVerbIsAddedWithItsInflection() {
        launchDictionary()
        element("user-dictionary-add").tap()
        fill(word: "Moeる", reading: "もえる")
        element("user-dictionary-part-of-speech").tap()
        let ichidan = app.buttons["一段動詞"]
        assertExists(ichidan, "品詞の選択肢が出ない")
        ichidan.tap()
        assertExists(text(containing: "Moeない"), "一段の活用の例が出ない")
        element("user-dictionary-part-of-speech").tap()
        let godan = app.buttons["五段動詞"]
        assertExists(godan, "五段を選べない")
        godan.tap()
        assertExists(text(containing: "Moeった"), "五段の活用の例に変わらない")
        element("user-dictionary-save").tap()
        assertExists(row(0), "追加した単語が出ない")
        XCTAssertTrue(row(0).label.contains("五段動詞"), "品詞が出ない: \(row(0).label)")
        // The choice is still there when editing
        row(0).tap()
        assertExists(text(containing: "Moeらない"), "選んだ活用が保存されていない")
    }

    func testSuppressedWordIsAdded() {
        launchDictionary()
        element("user-dictionary-add").tap()
        fill(word: "Sapporo", reading: "さっぽろ")
        element("user-dictionary-part-of-speech").tap()
        let suppressed = app.buttons["抑制単語"]
        assertExists(suppressed, "品詞の選択肢が出ない")
        suppressed.tap()
        assertExists(text(containing: "候補に出さない"), "抑制単語の説明が出ない")
        element("user-dictionary-save").tap()
        assertExists(row(0), "追加した単語が出ない")
        XCTAssertTrue(row(0).label.contains("抑制単語"), "抑制単語と分からない: \(row(0).label)")
    }

    func testIOSWordsAreShown() {
        launch("keyboard", environment: [
            "USER_DICTIONARY": "Sapporo=さっぽろ", "SYSTEM_DICTIONARY": "Sapporo=さっぽろ|Hakodate=はこだて",
        ])
        openDictionary()
        let first = element("system-dictionary-row-0")
        assertExists(first, "iOSの単語が出ない")
        XCTAssertTrue(first.label.contains("登録済み"), "重複が分からない: \(first.label)")
        let second = element("system-dictionary-row-1")
        XCTAssertTrue(second.label.contains("Hakodate"), "iOSの単語が違う: \(second.label)")
        XCTAssertFalse(second.label.contains("登録済み"), "重複していないのに登録済みと出る")
    }

    func testKatakanaReadingIsShownAsHiragana() {
        launchDictionary()
        element("user-dictionary-add").tap()
        fill(word: "Sapporo", reading: "サッポロ")
        element("user-dictionary-save").tap()
        assertExists(row(0), "追加した単語が出ない")
        XCTAssertTrue(row(0).label.contains("さっぽろ"), "ひらがなに直っていない: \(row(0).label)")
    }

    func testReadingWithLettersIsRejected() {
        launchDictionary()
        element("user-dictionary-add").tap()
        fill(word: "Sapporo", reading: "sapporo")
        element("user-dictionary-save").tap()
        let error = element("user-dictionary-error")
        assertExists(error, "読みの間違いが知らされない")
        XCTAssertTrue(error.label.contains("ひらがな"), "文言が違う: \(error.label)")
        // The screen stays open. Entering it again makes the notice disappear
        XCTAssertTrue(app.navigationBars["単語を追加"].exists)
        app.buttons["キャンセル"].tap()
        assertExists(emptyMessage(), "キャンセルしても登録されてしまった")
    }

    func testDuplicateIsRejected() {
        launchDictionary(words: "Sapporo=さっぽろ")
        assertExists(row(0), "最初の単語が出ない")
        element("user-dictionary-add").tap()
        fill(word: "Sapporo", reading: "さっぽろ")
        element("user-dictionary-save").tap()
        assertExists(text(containing: "もう登録されています"), "重複が知らされない")
        app.buttons["キャンセル"].tap()
        assertExists(row(0), "一覧に戻らない")
        XCTAssertFalse(row(1).exists, "重複した単語が足されている")
    }

    func testEditWord() {
        launchDictionary(words: "Sapporo=さっぽろ|Hakodate=はこだて")
        assertExists(row(1), "単語が出ない")
        row(0).tap()
        assertExists(app.navigationBars["単語を編集"], "編集の画面が出ない")
        let wordField = app.textFields["user-dictionary-word"]
        assertExists(wordField, "単語の入力欄が出ない")
        XCTAssertEqual(wordField.value as? String, "Sapporo", "今の単語が入っていない")
        XCTAssertEqual(app.textFields["user-dictionary-reading"].value as? String, "さっぽろ", "今のよみが入っていない")
        replaceText(wordField, with: "Sapporo2")
        element("user-dictionary-save").tap()
        assertGone(app.navigationBars["単語を編集"], "保存しても閉じない")
        XCTAssertTrue(row(0).label.contains("Sapporo2"), "編集が反映されない: \(row(0).label)")
        XCTAssertTrue(row(1).label.contains("Hakodate"), "ほかの単語が変わった: \(row(1).label)")
        XCTAssertFalse(row(2).exists, "編集で単語が増えた")
        // Still there after relaunching
        relaunch("keyboard")
        openDictionary()
        assertExists(row(0), "単語が保存されていない")
        XCTAssertTrue(row(0).label.contains("Sapporo2"))
    }

    func testEditCanBeCancelled() {
        launchDictionary(words: "Sapporo=さっぽろ")
        assertExists(row(0), "単語が出ない")
        row(0).tap()
        let wordField = app.textFields["user-dictionary-word"]
        assertExists(wordField, "編集の画面が出ない")
        replaceText(wordField, with: "Changed")
        app.buttons["キャンセル"].tap()
        assertGone(app.navigationBars["単語を編集"], "キャンセルで閉じない")
        XCTAssertTrue(row(0).label.contains("Sapporo"), "キャンセルしたのに変わった: \(row(0).label)")
    }

    func testDeleteWord() {
        launchDictionary(words: "Alpha=あ|Bravo=び")
        assertExists(row(1), "単語が出ない")
        swipeToDelete(row(0))
        assertGone(row(1), "削除できない")
        XCTAssertTrue(row(0).label.contains("Bravo"), "残る単語が違う: \(row(0).label)")
        // Still gone after relaunching
        relaunch("keyboard")
        openDictionary()
        assertExists(row(0), "単語が出ない")
        XCTAssertTrue(row(0).label.contains("Bravo"))
        XCTAssertFalse(row(1).exists, "削除が保存されていない")
        swipeToDelete(row(0))
        assertExists(emptyMessage(), "全部消しても空の案内が出ない")
    }

    // MARK: - Clearing conversion learning

    private func tapLearningReset() {
        let button = element("learning-reset")
        assertExists(app.navigationBars.firstMatch, "キーボードの画面が出ない")
        scrollTo(button)
        assertExists(button, "「変換の学習を消す」が出ない")
        button.tap()
        assertExists(app.staticTexts["変換の学習を消しますか？"], "確認が出ない")
    }

    func testLearningResetCancelDoesNothing() {
        launch("keyboard")
        XCTAssertFalse(element("learning-reset-status").exists, "最初から「消えます」と出ている")
        tapLearningReset()
        // On iPhone the dialog is an action sheet with a cancel button; in a popover (newer iOS) there is none,
        // and tapping outside the popover closes it
        let cancel = app.buttons["キャンセル"]
        if cancel.waitForExistence(timeout: 3) {
            cancel.tap()
        } else {
            let dismiss = app.otherElements["PopoverDismissRegion"]
            if dismiss.waitForExistence(timeout: 3) {
                dismiss.tap()
            } else {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.02)).tap()
            }
        }
        assertGone(app.staticTexts["変換の学習を消しますか？"], "キャンセルで確認が閉じない")
        XCTAssertFalse(element("learning-reset-status").exists, "キャンセルしたのに頼んだことになっている")
        // Even after relaunching, the request marker has not been written
        relaunch("keyboard")
        assertExists(app.navigationBars.firstMatch, "画面が出ない")
        scrollTo(element("learning-reset"))
        assertExists(element("learning-reset"), "「変換の学習を消す」が出ない")
        XCTAssertFalse(element("learning-reset-status").exists, "キャンセルしたのに印が書かれた")
    }

    func testLearningResetWritesMarkAndKeepsWords() {
        launch("keyboard", environment: ["USER_DICTIONARY": "Sapporo=さっぽろ"])
        tapLearningReset()
        element("learning-reset-confirm").tap()
        let status = element("learning-reset-status")
        assertExists(status, "頼んだあとの案内が出ない")
        XCTAssertTrue(status.label.contains("次にキーボードを開いたときに消えます"), "案内が違う: \(status.label)")
        // Even after relaunching, the request marker remains (the keyboard reads it the next time it appears)
        relaunch("keyboard")
        assertExists(app.navigationBars.firstMatch, "画面が出ない")
        scrollTo(element("learning-reset"))
        assertExists(element("learning-reset"), "「変換の学習を消す」が出ない")
        assertExists(element("learning-reset-status"), "頼んだ印が書かれていない")
        // Registered words are not erased. Their link is far above, and scrollTo only goes down, so start from the top again
        relaunch("keyboard")
        openDictionary()
        assertExists(row(0), "学習を消したら単語まで消えた")
    }
}

/// The basics of the app's own screens that run on every PR (suite smoke)
final class AppSmokeUITests: AppUITestCase {
    func testKeyboardSettingsOpen() {
        launch("keyboard", environment: ["DEVICE_MODEL": "iPhone19,4"])
        XCTAssertTrue(app.buttons["定型文"].waitForExistence(timeout: 10), "キーボードの画面が出ない")
        XCTAssertTrue(element("keyboard-setup").exists, "キーボードの追加の行がない")
        scrollTo(element("wide-alignment-flick-center"))
        XCTAssertTrue(element("wide-alignment-flick-center").exists)
    }
}

/// The (i) button: about this app, and the open source licenses
final class AboutUITests: AppUITestCase {
    func testAboutShowsNameVersionAndLicenses() {
        launch("keyboard")
        let about = element("about")
        assertExists(about, "(i) ボタンがない")
        about.tap()
        assertExists(element("about-title"), "このアプリについての画面が出ない")
        XCTAssertEqual(element("about-title").label, "Kanaria")
        XCTAssertTrue(element("about-version").label.hasPrefix("バージョン "), element("about-version").label)
        assertExists(element("about-privacy-policy"), "プライバシーポリシーのリンクがない")
        assertExists(element("about-feedback"), "ご意見・不具合を送るリンクがない")

        scrollTo(element("about-tips"))
        assertExists(element("about-tips"), "開発を応援する欄がない")
        scrollTo(element("about-licenses"))
        element("about-licenses").tap()
        let engine = element("license-AzooKeyKanaKanjiConverter")
        assertExists(engine, "ライセンスの一覧に変換エンジンがない")
        engine.tap()
        let text = element("license-text")
        assertExists(text, "ライセンスの本文が出ない")
        XCTAssertTrue(text.label.contains("MIT License"), "本文が違う")
    }

    func testChangelogListsVersions() {
        launch("keyboard")
        element("about").tap()
        let changelog = element("about-changelog")
        assertExists(changelog, "更新履歴の行がない")
        changelog.tap()
        assertExists(app.navigationBars["更新履歴"], "更新履歴の画面が出ない")
        // The oldest version is at the bottom
        scrollTo(element("changelog-1.0"))
        assertExists(element("changelog-1.0"), "1.0の更新内容がない")
    }
}

/// The introduction of the new features after an update
final class WhatsNewUITests: AppUITestCase {
    func testShownOnceAfterAnUpdate() {
        launch("keyboard", environment: ["WHATS_NEW_SEEN": "1.4"])
        assertExists(element("whats-new-title"), "更新のあとに新機能の紹介が出ない")
        element("whats-new-changelog").tap()
        assertExists(app.navigationBars["更新履歴"], "更新履歴の画面が出ない")
        // On the foldable's outer screen the button is not in the navigation bar, but in a toolbar at the side
        let back = app.buttons["BackButton"]
        assertExists(back, "戻るボタンが出ない")
        back.tap()
        let button = element("whats-new-continue")
        assertExists(button, "続けるボタンがない")
        button.tap()
        assertGone(element("whats-new-title"), "紹介が閉じない")

        relaunch("keyboard")
        assertExists(app.buttons["定型文"], "キーボードの画面が出ない")
        XCTAssertFalse(element("whats-new-title").waitForExistence(timeout: 3), "一度閉じた紹介がまた出た")
    }

    func testNotShownToNewUsers() {
        launch("keyboard")
        assertExists(app.buttons["定型文"], "キーボードの画面が出ない")
        XCTAssertFalse(element("whats-new-title").waitForExistence(timeout: 3), "初めて使う人に新機能の紹介が出た")
    }
}

/// Reporting a wrong conversion. The form is not really opened (OPEN_URL)
final class ConversionReportUITests: AppUITestCase {
    func testReportCanBeSentOnlyWhenFilledIn() {
        launch("keyboard", environment: ["OPEN_URL": "failed"])
        openReport()
        let send = app.buttons["report-send"]
        fillIn()
        // The keyboard covers the button
        scrollTo(send)
        assertExists(send, "フォームを開くボタンがない")
        XCTAssertTrue(send.isEnabled, "全部書いたのに送れない")
        // The form did not open: what was written stays
        send.tap()
        scrollBackTo(element("report-reading"))
        XCTAssertEqual(element("report-reading").value as? String, "kikai", "フォームが開かなかったのに、書いた内容が消えた")
        element("report-reading").tap()
        element("report-reading").typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5))
        scrollTo(send)
        XCTAssertFalse(send.isEnabled, "読みが空なのに送れる")
    }

    func testClosesOnceTheFormIsOpenAndCanRestoreTheReport() {
        launch("keyboard", environment: ["OPEN_URL": "opened"])
        openReport()
        XCTAssertFalse(element("report-restore").exists, "まだ何も送っていないのに、前の内容のボタンが出ている")
        fillIn()
        let send = app.buttons["report-send"]
        scrollTo(send)
        send.tap()
        assertExists(element("conversion-report"), "フォームを開いたのに、設定に戻らない")
        openReport()
        let restore = element("report-restore")
        assertExists(restore, "前に書いた内容を入れるボタンがない")
        restore.tap()
        assertGone(restore, "内容を入れたのに、ボタンが残っている")
        XCTAssertEqual(element("report-reading").value as? String, "kikai", "前に書いた内容が入らない")
    }

    private func openReport() {
        let entry = element("conversion-report")
        scrollTo(entry)
        entry.tap()
        assertExists(element("report-reading"), "報告の画面が出ない")
    }

    private func fillIn() {
        for (field, text) in [("report-reading", "kikai"), ("report-actual", "machine"), ("report-expected", "chance")] {
            scrollTo(element(field))
            element(field).tap()
            element(field).typeText(text)
        }
    }
}

/// The first row of the settings screen: how to add the keyboard, and what Full Access is for
final class KeyboardSetupUITests: AppUITestCase {
    func testSetupStepsAndFullAccess() {
        launch("keyboard")
        let link = element("keyboard-setup")
        assertExists(link, "キーボードの追加の行がない")
        link.tap()
        assertExists(element("setup-open-settings"), "設定を開くボタンがない")
        assertExists(element("setup-steps"), "追加の手順がない")
        scrollTo(element("setup-no-network"))
        assertExists(element("setup-no-network"), "通信しないことの説明がない")
    }
}

/// Kanaria Dev's "データのコピー" screen
final class DataCopyUITests: AppUITestCase {
    func testStartAndStopACopy() {
        launch("data-copy")
        let start = element("copy-fromKanaria")
        assertExists(start, "取り込みのボタンがない")
        XCTAssertTrue(element("copy-toKanaria").exists, "戻すボタンがない")
        start.tap()
        let confirm = app.buttons["Kanaria Devへコピー"]
        assertExists(confirm, "確認が出ない")
        confirm.tap()
        assertExists(element("copy-waiting"), "キーボードを開く案内が出ない")
        XCTAssertFalse(start.isEnabled, "コピーの途中でもう一度始められる")
        element("copy-stop").tap()
        assertGone(element("copy-waiting"), "やめても案内が残る")
        XCTAssertTrue(start.isEnabled)
    }
}

/// Kanaria Dev's record of what was typed
final class InputRecordUITests: AppUITestCase {
    func testPauseAndDelete() {
        launch("input-record")
        let toggle = app.switches["record-toggle"]
        assertExists(toggle, "記録のスイッチがない")
        XCTAssertEqual(toggle.value as? String, "1", "はじめから記録していない")
        XCTAssertTrue(element("record-export").exists, "書き出すボタンがない")

        element("record-delete").tap()
        assertExists(app.staticTexts["2件の記録を削除しますか？"], "件数つきの確認が出ない")
        // The dialog's button has the same label as the one on the screen, which comes first
        let buttons = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "削除", "record-delete"))
        buttons.firstMatch.tap()
        assertExists(element("record-empty"), "削除しても記録が残っている")
    }
}

/// Kanaria Dev's lookup of Syrinx's candidates
final class SyrinxLookupUITests: AppUITestCase {
    func testTurningTheDictionaryOff() {
        launch("syrinx-lookup", environment: ["READING": "かなりあ", "USER_DICTIONARY": "KANARIA=かなりあ"])
        let registered = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'lookup-row-' AND label CONTAINS 'KANARIA'")).firstMatch
        assertExists(registered, "登録した単語が候補にない")
        XCTAssertTrue(registered.label.contains("単語登録があるので出ている"), registered.label)
        let toggle = app.switches["lookup-dictionary"]
        flip(toggle)
        assertGone(registered, "単語登録をオフにしても候補に残る")
        assertExists(element("lookup-row-1"), "候補が消えた")
    }
}
