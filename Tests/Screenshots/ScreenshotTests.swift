import StoreKitTest
import XCTest

/// Takes the App Store screenshots: the keyboard screens in the keyboard test host, the app's own screens in Kanaria.
/// The workflow installs both apps and fixes the status bar before this runs.
/// The app is launched with made-up snippets (DemoData, Debug builds only). Each screenshot is kept as an
/// attachment of the result bundle, named like "01-flick"
final class ScreenshotTests: XCTestCase {
    private let app = XCUIApplication()

    func testTakeScreenshots() throws {
        continueAfterFailure = false
        executionTimeAllowance = 1800
        // The themes are shown with their prices in yen: without a local store, the simulator asks the App Store of the US
        let store = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Kanaria", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: store)
        session.resetToDefaultState()
        session.clearTransactions()
        app.launchArguments = ["-KanariaDemoData", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]

        // 1 and 2: the keyboard screens are taken in the keyboard test host (a plain note screen with the same
        // keyboard). In the simulator, the real keyboard's candidate bar comes out blurred; on a device it is sharp
        let host = XCUIApplication(bundleIdentifier: "tech.web-apps.kanaria.tests.KeyboardTestHost")

        takeKeyboardScreenshots(host: host, style: "standard")
        // The same two screens in the other looks, to check how the keys look in each style. Not App Store screenshots:
        // the workflow puts them in their own artifact (named without a number)
        takeKeyboardScreenshots(host: host, style: "flat")
        takeKeyboardScreenshots(host: host, style: "outline")

        // Themes: colors only, the outline look, and a photo behind the keys. For checking
        for (name, settings) in [
            ("sakura-flick", ["THEME": "sakura"]), ("nightsky-flick", ["THEME": "nightsky"]), ("fireplace-flick", ["THEME": "fireplace"]), ("ice-flick", ["THEME": "ice"]),
            ("grass-flick", ["THEME": "grass", "KEY_STYLE": "outline"]), ("photo-flick", ["THEME": "ice", "THEME_PHOTO": "1"]),
        ] {
            takeWidthScreenshot(host: host, name: name, settings.merging(["LAYOUT": "flick"]) { $1 }, waitFor: "flick-あ")
        }

        // The keys on both sides of a wide screen, shrunk to fit (the simulator cannot open the iPhone Duo).
        // Also in the artifact for checking, not for the App Store
        takeBothSidesScreenshot(host: host, layout: "flick", waitFor: "flick-あ")
        takeBothSidesScreenshot(host: host, layout: "qwerty", waitFor: "key-q")
        // The width and the space between the two sides chosen in the settings
        takeWidthScreenshot(host: host, name: "wide-flick", ["LAYOUT": "flick", "WIDE_ALIGNMENT": "trailing", "WIDE_WIDTH": "540", "HOST_WIDTH": "790"], waitFor: "flick-あ")
        takeWidthScreenshot(host: host, name: "gap-flick", ["LAYOUT": "flick", "WIDE_ALIGNMENT": "both", "SIDE_GAP": "250", "HOST_WIDTH": "790"], waitFor: "flick-あ")
        // The keyboard narrowed and moved to the right on the outer screen of the iPhone Duo
        takeWidthScreenshot(host: host, name: "outer-flick", ["LAYOUT": "flick", "OUTER_ALIGNMENT": "trailing", "HOST_WIDTH": "466"], waitFor: "flick-あ")
        takeWidthScreenshot(host: host, name: "outer-qwerty", ["LAYOUT": "qwerty", "OUTER_ALIGNMENT": "trailing", "HOST_WIDTH": "466"], waitFor: "key-q")

        // Japanese on QWERTY (Kanaria Dev), on a phone and on both sides and the whole width of a wide screen
        let romaji = ["LAYOUT": "romaji", "ROMAJI": "1"]
        takeWidthScreenshot(host: host, name: "romaji-qwerty", romaji, typing: ["k", "a", "n", "j", "i", "h", "e", "n", "k", "a", "n"], waitFor: "key-q")
        for alignment in ["both", "stretch"] {
            takeWidthScreenshot(
                host: host, name: "romaji\(alignment)-qwerty", romaji.merging(["WIDE_ALIGNMENT": alignment, "HOST_WIDTH": "790"]) { $1 },
                typing: ["k", "a"], waitFor: "key-q"
            )
        }

        // The snippet list with an open category (for checking)
        takeSnippetMenuScreenshot(host: host)

        // 3. Snippets registered in the app
        app.launch()
        let snippets = app.buttons["定型文"].firstMatch
        XCTAssertTrue(snippets.waitForExistence(timeout: 30), "定型文の行が出ない")
        snippets.tap()
        let demoSnippet = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "よろしくお願いいたします")).firstMatch
        XCTAssertTrue(demoSnippet.waitForExistence(timeout: 15), "デモの定型文が出ない")
        sleep(1)
        snapshot("03-snippets")

        // 4. The app's settings screen
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["定型文"].firstMatch.waitForExistence(timeout: 30))
        sleep(1)
        snapshot("04-settings")

        // The arranged QWERTY symbols, on the keyboard and in the settings. For checking, like the other key looks
        takeSymbolLayoutScreenshots(host: host)
        // The symbols on the flicks, shown on the keys
        takeFlickSymbolScreenshots(host: host)
        // The same for the function keys: both keyboards with the sides exchanged
        takeFunctionKeyScreenshots(host: host)
        takeThemeScreenshots()
        takeKeyFontScreenshots(host: host)
        takeTipScreenshot()
        takeWideScreenSettingsScreenshot()
        takeAboutScreenshots()
        takeWhatsNewScreenshot()
        session.clearTransactions()
    }

    /// The keyboards in each font of the keys, and the screen to choose it, also used for its review in App Store Connect
    private func takeKeyFontScreenshots(host: XCUIApplication) {
        for id in ["lineSeed", "mincho", "yujiBoku", "dot", "dela", "marker", "hachimaru", "reggae", "stick", "zero"] {
            takeKeyboardScreenshots(host: host, style: "standard", font: id)
        }
        // With another look of the keys and with themes
        for (name, settings) in [
            ("dotdark-flick", ["KEY_FONT": "dot", "THEME": "nightsky"]), ("hachisakura-flick", ["KEY_FONT": "hachimaru", "THEME": "sakura"]),
            ("markerline-flick", ["KEY_FONT": "marker", "KEY_STYLE": "outline"]), ("delaflat-flick", ["KEY_FONT": "dela", "KEY_STYLE": "flat"]),
        ] {
            takeWidthScreenshot(host: host, name: name, settings.merging(["LAYOUT": "flick"]) { $1 }, waitFor: "flick-あ")
        }

        app.launch()
        let link = element("key-fonts")
        for _ in 0..<8 where !(link.exists && link.isHittable) { app.swipeUp() }
        sleep(1)
        link.tap()
        let font = element("key-font-dot")
        XCTAssertTrue(font.waitForExistence(timeout: 15), "フォントの画面が出ない")
        sleep(1)
        snapshot("fonts-settings")
        for _ in 0..<4 where !font.isHittable { app.swipeUp(velocity: .slow) }
        font.tap()
        showPrice("purchase-dotFont", "100")
        snapshot("displayfonts-settings")
        app.terminate()
    }

    /// The theme screens in the app: one for each product, also used for its review in App Store Connect
    private func takeThemeScreenshots() {
        app.launch()
        let link = element("themes")
        for _ in 0..<8 where !(link.exists && link.isHittable) { app.swipeUp() }
        sleep(1)
        link.tap()
        let theme = element("theme-sakura")
        XCTAssertTrue(theme.waitForExistence(timeout: 15), "着せ替えの画面が出ない")
        for _ in 0..<4 where !theme.isHittable { app.swipeUp() }
        theme.tap()
        sleep(2)
        showPrice("purchase-springThemes", "200")
        snapshot("themes-settings")
        let winter = element("theme-nightsky")
        for _ in 0..<4 where !(winter.exists && winter.isHittable) { app.swipeUp() }
        winter.tap()
        sleep(2)
        showPrice("purchase-winterThemes", "200")
        snapshot("winter-settings")
        let add = element("theme-add")
        for _ in 0..<6 where !(add.exists && add.isHittable) { app.swipeUp() }
        add.tap()
        sleep(2)
        showPrice("purchase-customThemes", "300")
        snapshot("editor-settings")
        app.terminate()
    }

    /// The tips at the bottom of the About screen, all three in one, also used for their review in App Store Connect
    private func takeTipScreenshot() {
        app.launch()
        let about = element("about")
        XCTAssertTrue(about.waitForExistence(timeout: 30), "(i) ボタンが出ない")
        about.tap()
        XCTAssertTrue(element("about-title").waitForExistence(timeout: 15), "このアプリについての画面が出ない")
        for (size, price) in [("small", "300"), ("medium", "800"), ("large", "1,500")] {
            showPrice("tech.web_apps.kanaria.tip.\(size)", price)
        }
        snapshot("tips-settings")
        app.terminate()

        // The thanks after sending one, for checking
        let arguments = app.launchArguments
        app.launchArguments += ["-KanariaTipThanks"]
        app.launch()
        XCTAssertTrue(about.waitForExistence(timeout: 30), "(i) ボタンが出ない")
        about.tap()
        let thanks = element("tip-thanks")
        // Without swiping: the screen brings them into view by itself
        XCTAssertTrue(thanks.waitForExistence(timeout: 15), "お礼が出ない")
        sleep(2)
        XCTAssertTrue(app.frame.contains(thanks.frame), "お礼が画面からはみ出している")
        snapshot("thanks-settings")
        app.terminate()
        app.launchArguments = arguments
    }

    /// "About this app" and the list of what changed in each version. For checking
    private func takeAboutScreenshots() {
        app.launch()
        let about = element("about")
        XCTAssertTrue(about.waitForExistence(timeout: 30), "(i) ボタンがない")
        about.tap()
        let changelog = element("about-changelog")
        XCTAssertTrue(changelog.waitForExistence(timeout: 15), "更新履歴の行がない")
        sleep(1)
        snapshot("about-settings")
        changelog.tap()
        XCTAssertTrue(app.navigationBars["更新履歴"].waitForExistence(timeout: 15), "更新履歴の画面が出ない")
        sleep(1)
        snapshot("changelog-settings")
        app.terminate()
    }

    /// The introduction of the new features, as after an update from the first version. For checking
    private func takeWhatsNewScreenshot() {
        let arguments = app.launchArguments
        app.launchArguments += ["-whatsNewSeenVersion", "1.0"]
        app.launch()
        XCTAssertTrue(element("whats-new-title").waitForExistence(timeout: 30), "新機能の紹介が出ない")
        sleep(2)
        snapshot("whatsnew-settings")
        app.terminate()
        app.launchArguments = arguments
    }

    /// Brings a purchase button onto the screen and checks that its price is the one in Kanaria.storekit
    private func showPrice(_ identifier: String, _ price: String) {
        let button = element(identifier)
        for _ in 0..<4 where !(button.exists && button.isHittable) { app.swipeUp(velocity: .slow) }
        sleep(1)
        XCTAssertTrue(button.exists && button.label.contains(price), "\(identifier) の価格が円で出ない")
    }

    /// The settings for the wide screen, shown as on the iPhone Duo: flick with the candidates beside it, QWERTY narrowed
    private func takeWideScreenSettingsScreenshot() {
        app.terminate()
        app.launchEnvironment["DEVICE_MODEL"] = "iPhone19,4"
        app.launch()
        for identifier in ["wide-alignment-flick-candidatesRight", "wide-alignment-qwerty-trailing", "wide-width-qwerty"] {
            let target = element(identifier)
            for _ in 0..<8 where !(target.exists && target.isHittable) { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(target.exists, "\(identifier) が出ない")
            sleep(1)
            if !identifier.hasPrefix("wide-width") { target.tap() }
        }
        sleep(1)
        snapshot("wide-settings")
        app.terminate()
        app.launchEnvironment["DEVICE_MODEL"] = nil
    }

    private func takeSnippetMenuScreenshot(host: XCUIApplication) {
        host.launchEnvironment = [
            "SCREENSHOT": "1", "LAYOUT": "flick",
            "SNIPPETS": "仕事>お世話になっております。|仕事>よろしくお願いいたします。|仕事>承知しました。|家>今から帰ります|おはようございます|ありがとうございます",
            // Onto the first category's row, then into its second snippet
            "SNIPPET_MENU": "90,125 250,160",
        ]
        host.launch()
        XCTAssertTrue(element("flick-あ", in: host).waitForExistence(timeout: 60), "テスト用アプリのキーボードが出ない")
        sleep(1)
        snapshot("snippets-flick")
        host.terminate()
    }

    private func takeFunctionKeyScreenshots(host: XCUIApplication) {
        app.launch()
        let link = element("function-key-layout")
        for _ in 0..<8 where !(link.exists && link.isHittable) { app.swipeUp() }
        sleep(1)
        link.tap()
        let key = element("function-key-globe")
        XCTAssertTrue(key.waitForExistence(timeout: 15), "機能キーの画面が出ない")
        key.tap()
        sleep(1)
        snapshot("functions-settings")
        app.segmentedControls["function-key-board"].buttons["QWERTY"].tap()
        sleep(1)
        snapshot("functionsq-settings")
        app.terminate()

        let mirrored = ##"{"flick": ["delete", "left", "space", "enter", "dismiss", "right", "switch", "globe"], "##
            + ##""qwerty": ["enter", "left", "right", "space", "dismiss", "globe", "switch"]}"##
        for (layout, key) in [("flick", "flick-あ"), ("qwerty", "key-q")] {
            host.launchEnvironment = ["SCREENSHOT": "1", "LAYOUT": layout, "FUNCTION_KEY_LAYOUT": mirrored]
            host.launch()
            XCTAssertTrue(element(key, in: host).waitForExistence(timeout: 60), "左右を入れ替えたキーボードが出ない")
            sleep(1)
            snapshot("mirrored-\(layout)")
            host.terminate()
        }
    }

    private func takeFlickSymbolScreenshots(host: XCUIApplication) {
        app.launch()
        let link = element("flick-symbols")
        for _ in 0..<8 where !(link.exists && link.isHittable) { app.swipeUp() }
        sleep(1)
        link.tap()
        let key = element("flick-symbol-key-や")
        XCTAssertTrue(key.waitForExistence(timeout: 15), "フリックの記号の画面が出ない")
        key.tap()
        sleep(1)
        snapshot("hints-settings")
        for (page, key) in [("英字", "."), ("数字", "1")] {
            app.segmentedControls["flick-symbols-page"].buttons[page].tap()
            element("flick-symbol-key-\(key)").tap()
            sleep(1)
            snapshot("hints\(page == "英字" ? "e" : "n")-settings")
        }
        app.segmentedControls["flick-symbols-page"].buttons["QWERTY"].tap()
        element("flick-symbol-key-q").tap()
        sleep(1)
        snapshot("hintsq-settings")
        app.terminate()

        let symbols = ##"{"kana/や/1": "（", "kana/や/3": "）", "qwerty/q/1": "@", "qwerty/w/1": "#", "qwerty/w/3": "&", "##
            + ##""qwerty/m/1": "(", "qwerty/m/2": "[", "qwerty/m/3": ")", "qwerty/m/4": "]"}"##
        for (layout, key) in [("flick", "flick-あ"), ("qwerty", "key-q")] {
            host.launchEnvironment = [
                "SCREENSHOT": "1", "LAYOUT": layout, "FLICK_SYMBOLS": symbols, "FLICK_SYMBOL_HINTS": "1", "QWERTY_FLICK_DIGITS": "1",
            ]
            host.launch()
            XCTAssertTrue(element(key, in: host).waitForExistence(timeout: 60), "記号を出したキーボードが出ない")
            sleep(1)
            snapshot("hints-\(layout)")
            host.terminate()
        }
    }

    private func takeSymbolLayoutScreenshots(host: XCUIApplication) {
        app.terminate()
        app.launch()
        let link = element("symbol-layout")
        for _ in 0..<8 where !(link.exists && link.isHittable) { app.swipeUp() }
        sleep(1)
        link.tap()
        let key = element("symbol-key-0-1-0")
        XCTAssertTrue(key.waitForExistence(timeout: 15), "記号の並びの画面が出ない")
        key.tap()
        sleep(1)
        snapshot("symbols-settings")
        app.terminate()

        host.launchEnvironment = [
            "SCREENSHOT": "1", "LAYOUT": "qwerty",
            "SYMBOL_LAYOUT": #"{"0-1-0": ["+", "", "=", "", "*"], "1-0-8": ["-", "", "", "", ""]}"#,
        ]
        host.launch()
        XCTAssertTrue(host.buttons["123"].waitForExistence(timeout: 60), "QWERTY のキーボードが出ない")
        host.buttons["123"].tap()
        XCTAssertTrue(element("key-+", in: host).waitForExistence(timeout: 15), "並びが変わっていない")
        sleep(1)
        snapshot("symbols-qwerty")
        host.terminate()
    }

    /// The two keyboard screens (flick, QWERTY) with the keys in the given look (KEY_STYLE: standard / flat / outline)
    private func takeKeyboardScreenshots(host: XCUIApplication, style: String, font: String? = nil) {
        let look = ["SCREENSHOT": "1", "KEY_STYLE": style].merging(font.map { ["KEY_FONT": $0] } ?? [:]) { $1 }
        // 1. Flick: a reading being typed, with its candidates
        host.launchEnvironment = look.merging(["LAYOUT": "flick", "TEXT_BEFORE": "明日の天気は晴れ。\n"]) { $1 }
        host.launch()
        XCTAssertTrue(element("flick-あ", in: host).waitForExistence(timeout: 60), "テスト用アプリのキーボードが出ない")
        // あした (あ, さ to the left = し, た)
        flick("あ", in: host)
        flick("さ", dx: -40, in: host)
        flick("た", in: host)
        XCTAssertTrue(element("candidate-1", in: host).waitForExistence(timeout: 30), "変換の候補が出ない")
        sleep(2)
        snapshot(font.map { "\($0.lowercased())-flick" } ?? (style == "standard" ? "01-flick" : "\(style)-flick"))

        // 2. QWERTY: the rest of a word being typed is offered
        host.terminate()
        host.launchEnvironment = look.merging(["LAYOUT": "qwerty", "TEXT_BEFORE": "See you tomorrow. "]) { $1 }
        host.launch()
        XCTAssertTrue(element("key-h", in: host).waitForExistence(timeout: 60), "QWERTY のキーボードが出ない")
        for key in ["h", "e", "l"] {
            element("key-\(key)", in: host).tap()
        }
        XCTAssertTrue(element("candidate-0", in: host).waitForExistence(timeout: 15), "単語の続きの候補が出ない")
        sleep(2)
        snapshot(font.map { "\($0.lowercased())-qwerty" } ?? (style == "standard" ? "02-qwerty" : "\(style)-qwerty"))
        host.terminate()
    }

    private func takeBothSidesScreenshot(host: XCUIApplication, layout: String, waitFor key: String) {
        takeWidthScreenshot(host: host, name: "both-\(layout)", ["LAYOUT": layout, "WIDE_ALIGNMENT": "both", "HOST_WIDTH": "790"], waitFor: key)
    }

    private func takeWidthScreenshot(host: XCUIApplication, name: String, _ settings: [String: String], typing letters: [String] = [], waitFor key: String) {
        host.launchEnvironment = settings.merging(["SCREENSHOT": "1"]) { $1 }
        host.launch()
        XCTAssertTrue(element(key, in: host).waitForExistence(timeout: 60), "\(name) のキーボードが出ない")
        if letters.isEmpty {
            element(key, in: host).tap()
        }
        for letter in letters {
            element("key-\(letter)", in: host).tap()
        }
        sleep(2)
        snapshot(name)
        host.terminate()
    }

    private func element(_ identifier: String, in target: XCUIApplication? = nil) -> XCUIElement {
        (target ?? app).descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func flick(_ key: String, dx: CGFloat = 0, dy: CGFloat = 0, in target: XCUIApplication) {
        let start = element("flick-\(key)", in: target).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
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
