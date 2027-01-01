import XCTest

/// A few tests that check only the basics of everyday input and run on every PR (suite smoke)
final class KeyboardSmokeUITests: KeyboardUITestCase {
    func testTapTypesCenterCharacter() {
        launch()
        tapKey("あ")
        waitForMarked("あ")
    }

    func testFlickTypesEachDirection() {
        launch()
        flick("flick-あ", dx: -40)
        flick("flick-あ", dy: -40)
        flick("flick-あ", dx: 40)
        flick("flick-あ", dy: 40)
        waitForMarked("いうえお")
    }

    func testTappingCandidateCommits() {
        launch()
        typeKana("あい")
        waitForMarked("あい")
        let candidate = element("candidate-0")
        XCTAssertTrue(candidate.waitForExistence(timeout: 15))
        candidate.tap()
        waitForMarked("")
        XCTAssertNotEqual(committed, "|")
    }

    func testConfirmKeyCommitsKana() {
        launch()
        tapKey("あ")
        waitForMarked("あ")
        app.buttons["確定"].tap()
        waitForCommitted("あ|")
    }

    func testConvertKeyOpensPanelAndConfirmCommits() {
        launch()
        typeKanji()
        app.buttons["変換"].tap()
        waitForExistence("panel-candidate-0")
        XCTAssertTrue(wait(for: element("marked"), "label != %@", "M:かんじ"), "変換しても候補が選ばれない")
        app.buttons["確定"].tap()
        waitForMarked("")
        waitForExistence("flick-あ")
        XCTAssertNotEqual(committed, "|")
    }

    func testDeleteTapDeletesOneCharacter() {
        launch(before: "abc")
        element("delete").tap()
        waitForCommitted("ab|")
    }
}

/// Kana input, candidates, and conversion (suite ui)
final class KeyboardKanaUITests: KeyboardUITestCase {
    /// When "あ" is flicked down, lifting the finger over the "た" key below still gives "お"
    func testFlickDownOverTheKeyBelowStillTypesO() {
        launch()
        flick("flick-あ", dy: 60)
        waitForMarked("お")
    }

    /// The flick distance can be set for all keys and per key (moving 20pt: a flick at 16pt, a tap at 32pt)
    func testFlickSensitivitySettings() {
        launch(settings: ["FLICK_DISTANCE": "32", "FLICK_DISTANCE_KEYS": "kana/か=8"])
        flick("flick-あ", dx: -20)
        waitForMarked("あ")
        // "か" has its own, more sensitive setting
        flick("flick-か", dx: -20)
        waitForMarked("あき")
    }

    func testDakutenKeyCycles() {
        launch()
        tapKey("は")
        app.buttons["゛゜小"].tap()
        waitForMarked("ば")
        app.buttons["゛゜小"].tap()
        waitForMarked("ぱ")
        app.buttons["゛゜小"].tap()
        waitForMarked("は")
    }

    func testDakutenKeyFlicks() {
        launch()
        tapKey("は")
        flick("flick-゛゜小", dx: 40)
        waitForMarked("ぱ")
        flick("flick-゛゜小", dx: -40)
        waitForMarked("ば")
    }

    /// The key that stops learning, put in the place of the left arrow in the settings
    func testLearningKey() {
        launch(settings: [
            "FUNCTION_KEY_LAYOUT": #"{"flick":["dismiss","learning","switch","globe","delete","right","space","enter"]}"#
        ])
        let key = element("learning-pause"), mark = element("learning-paused")
        XCTAssertTrue(key.waitForExistence(timeout: 5), "学習を止めるキーが出ない")
        XCTAssertFalse(mark.exists)
        key.tap()
        XCTAssertTrue(mark.waitForExistence(timeout: 5), "止めている印が出ない")
        key.tap()
        XCTAssertTrue(mark.waitForNonExistence(timeout: 5), "学習が再開しない")
    }

    /// Even if the finger slips a little (6pt), it commits as a tap on the candidate
    func testCandidateTapWithSmallDriftStillCommits() {
        launch()
        tapKey("あ")
        waitForMarked("あ")
        let candidate = element("candidate-0")
        XCTAssertTrue(candidate.waitForExistence(timeout: 15))
        let start = candidate.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 6, dy: 3)))
        waitForMarked("")
        XCTAssertNotEqual(committed, "|")
    }

    /// Even if the candidate strip is dragged sideways to scroll, no candidate is selected
    func testHorizontalScrollOnCandidatesDoesNotSelect() {
        launch()
        tapKey("か")
        waitForMarked("か")
        let candidate = element("candidate-1")
        XCTAssertTrue(candidate.waitForExistence(timeout: 15))
        let start = candidate.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -150, dy: 0)))
        // If it had been selected it would commit and disappear, so after waiting a moment it must still be composing
        XCTAssertFalse(wait(for: element("marked"), "label != %@", "M:か", timeout: 1.5), "なぞっただけで候補が選ばれた")
        XCTAssertEqual(committed, "|")
    }

    func testNextCandidateChangesSelection() {
        launch()
        typeKanji()
        app.buttons["変換"].tap()
        waitForExistence("panel-candidate-1")
        XCTAssertTrue(wait(for: element("marked"), "label != %@", "M:かんじ"))
        let first = marked
        app.buttons["次候補"].tap()
        XCTAssertTrue(wait(for: element("marked"), "label != %@", "M:\(first)"), "次候補で選び直されない")
        // Tapping a candidate in the list also commits
        element("panel-candidate-0").tap()
        waitForMarked("")
        waitForExistence("flick-あ")
    }

    /// Shrinking the conversion range with ⇤ and committing commits only that part, and the list stays open and continues converting the rest
    func testRangeShrinkInPanelCommitsOnlyThePrefix() {
        launch()
        typeKanji()
        app.buttons["変換"].tap()
        waitForExistence("range-shrink")
        // ⇤ ⇥ must not be squeezed thin by the horizontally expanding "next candidate" and "commit"
        XCTAssertGreaterThanOrEqual(element("range-shrink").frame.width, 44, "⇤ が細い: \(element("range-shrink").frame)")
        XCTAssertGreaterThanOrEqual(element("range-extend").frame.width, 44, "⇥ が細い: \(element("range-extend").frame)")
        // Shrink to "か". The unconfirmed text becomes the candidate for "か" and the still-hiragana "んじ".
        // Before shrinking, the first candidate for the whole "かんじ" (漢字) is shown, so if it ends in "んじ" it has shrunk.
        // The first candidate for "か" can also be the hiragana "か" (because prediction candidates are not shown while the range is being shrunk)
        XCTAssertFalse(marked.hasSuffix("んじ"), "縮める前から「んじ」で終わっている: \(marked)")
        element("range-shrink").tap()
        element("range-shrink").tap()
        XCTAssertTrue(
            wait(for: element("marked"), "label ENDSWITH %@", "んじ"),
            "範囲が「か」に縮まらない（実際: \(marked)）"
        )
        app.buttons["確定"].tap()
        XCTAssertTrue(wait(for: element("committed"), "label != %@", "C:|"), "範囲の部分が確定されない")
        let prefix = String(committed.dropLast())
        // Something remains, so the list stays open
        XCTAssertTrue(
            element("panel-candidate-0").waitForExistence(timeout: 15),
            "残りの変換に続かない（確定: \(committed)、未確定: \(marked)）"
        )
        XCTAssertFalse(marked.isEmpty, "残りが消えた（確定: \(committed)）")
        app.buttons["確定"].tap()
        waitForMarked("")
        XCTAssertTrue(committed.hasPrefix(prefix), "前に確定した部分が消えた: \(committed)")
        XCTAssertGreaterThan(committed.count - 1, prefix.count, "残りが確定されない: \(committed)")
    }

    func testClosingPanelReturnsToKeysWithKana() {
        launch()
        typeKanji()
        app.buttons["変換"].tap()
        waitForExistence("panel-close")
        element("panel-close").tap()
        waitForExistence("flick-あ")
        waitForMarked("かんじ")
    }

    /// Shrinking the range with ← while composing and tapping a candidate commits only that part, and the rest stays composing (partial commit)
    func testArrowAndCandidateTapCommitsOnlyThePrefix() {
        launch()
        typeKanji()
        element("cursor-left").tap()
        // Of the candidates for "かん", those not containing "じ" (excluding prediction candidates that include beyond the range, such as "感じ")
        let candidate = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'candidate-' AND NOT (label CONTAINS 'じ')"))
            .firstMatch
        XCTAssertTrue(candidate.waitForExistence(timeout: 15), "「かん」の候補が出ない")
        let text = candidate.label
        candidate.tap()
        waitForMarked("じ")
        waitForCommitted("\(text)|")
        app.buttons["確定"].tap()
        waitForCommitted("\(text)じ|")
        waitForMarked("")
    }

    func testArrowsMoveCursorWhenNotComposing() {
        launch(before: "ab")
        element("cursor-left").tap()
        waitForCommitted("a|b")
        element("cursor-right").tap()
        waitForCommitted("ab|")
    }

    func testEnterAndSpaceWhenNotComposing() {
        launch(before: "a")
        app.buttons["空白"].tap()
        waitForCommitted("a |")
        app.buttons["改行"].tap()
        waitForCommitted("a ⏎|")
    }

    func testDismissKeyCommitsComposingText() {
        launch()
        tapKey("あ")
        waitForMarked("あ")
        element("dismiss").tap()
        waitForCommitted("あ|")
        waitForMarked("")
    }

    /// When sent without committing in LINE and the app empties the field. The next typed characters do not mix with the already-sent text
    func testHostClearingFieldDiscardsComposition() {
        launch()
        typeKana("あい")
        waitForMarked("あい")
        element("host-clear").tap()
        waitForMarked("")
        tapKey("か")
        waitForMarked("か")
        app.buttons["確定"].tap()
        waitForCommitted("か|")
    }
}

/// The delete key (suite ui)
final class KeyboardDeleteUITests: KeyboardUITestCase {
    func testDeleteFlickLeftDeletesToLineStart() {
        launch(before: "abc\ndef")
        flickDelete(dx: -70)
        waitForCommitted("abc⏎|")
    }

    func testDeleteFlickUpDeletesToLineEndThenTheNewline() {
        launch(before: "abc\nde", after: "f\nghi")
        flickDelete(dy: -70)
        waitForCommitted("abc⏎de|⏎ghi")
        // It is already at the end of the line, so next it deletes one newline
        flickDelete(dy: -70)
        waitForCommitted("abc⏎de|ghi")
    }

    func testLongPressRepeatsDelete() {
        let text = "abcdefghijklmnopqrstuvwxyz"
        launch(before: text)
        element("delete").press(forDuration: 1.5)
        // Deletion occurs from 0.4 seconds at 0.08-second intervals, so far more than one character is deleted
        XCTAssertTrue(
            wait(for: element("committed"), "label.length <= %d", text.count + 3 - 5),
            "長押しで連続して消えない（実際: \(committed)）"
        )
    }

    /// With sensitivity set to "much duller" (64pt), moving 45pt does not become a line delete and deletes just one character
    func testDullSensitivityNeedsLongerFlick() {
        launch(before: "abc\ndef", settings: ["DELETE_FLICK_DISTANCE": "64"])
        flickDelete(dx: -45)
        waitForCommitted("abc⏎de|")
        flickDelete(dx: -80)
        waitForCommitted("abc⏎|")
    }

    /// With sensitivity set to "sensitive" (16pt), 24pt becomes a line delete
    func testSensitiveSettingDeletesLineWithShortFlick() {
        launch(before: "abc\ndef", settings: ["DELETE_FLICK_DISTANCE": "16"])
        flickDelete(dx: -24)
        waitForCommitted("abc⏎|")
    }

    func testDeleteWhileComposingRemovesComposingCharacter() {
        launch(before: "x")
        typeKana("あい")
        waitForMarked("あい")
        element("delete").tap()
        waitForMarked("あ")
        waitForCommitted("x|")
    }
}

/// The switch key and English and numeric flicks (suite ui)
final class KeyboardModeUITests: KeyboardUITestCase {
    func testModeKeyCyclesKanaEnglishNumber() {
        launch()
        app.buttons["ABC"].tap()
        waitForExistence("flick-a")
        app.buttons["☆123"].tap()
        waitForExistence("flick-1")
        app.buttons["あいう"].tap()
        waitForExistence("flick-あ")
    }

    func testEnglishFlicksAndSingleShift() {
        launch()
        app.buttons["ABC"].tap()
        waitForExistence("flick-a")
        element("shift").tap()
        // While shifted, the key's characters are uppercase
        waitForExistence("flick-A")
        tapKey("A")
        waitForCommitted("A|")
        // Typing one character resets the shift
        waitForExistence("flick-a")
        flick("flick-a", dx: -40)
        flick("flick-a", dy: -40)
        waitForCommitted("Abc|")
    }

    func testEnglishCapsLock() {
        launch()
        app.buttons["ABC"].tap()
        waitForExistence("flick-a")
        element("shift").tap()
        element("shift").tap()
        waitForExistence("flick-A")
        tapKey("A")
        waitForCommitted("A|")
        tapKey("A")
        waitForCommitted("AA|")
        element("shift").tap()
        waitForExistence("flick-a")
        tapKey("a")
        waitForCommitted("AAa|")
    }

    func testNumberSymbolFlicks() {
        launch()
        app.buttons["ABC"].tap()
        app.buttons["☆123"].tap()
        waitForExistence("flick-1")
        tapKey("1")
        flick("flick-1", dx: -40)
        flick("flick-1", dy: -40)
        flick("flick-1", dx: 40)
        flick("flick-0", dx: -40)
        waitForCommitted("1☆♪→〜|")
    }

    /// Symbols put on the keys of the English and numbers pages in the settings, on taps and flicks
    func testChosenSymbolsOnEnglishAndNumberPages() {
        let symbols = ##"{"english/./0": "…", "english/@/1": "é", "number/1/1": "★", "number/1/4": "♭", "number/(/2": "{"}"##
        launch(settings: ["FLICK_SYMBOLS": symbols])
        app.buttons["ABC"].tap()
        waitForExistence("flick-…")
        tapKey("…")
        flick("flick-…", dx: -40)
        element("shift").tap()
        waitForExistence("flick-A")
        // The chosen letter follows the shift, as on QWERTY
        flick("flick-@", dx: -40)
        waitForCommitted("…,É|")
        app.buttons["☆123"].tap()
        waitForExistence("flick-1")
        flick("flick-1", dx: -40)
        flick("flick-1", dy: 40)
        tapKey("1")
        flick("flick-(", dy: -40)
        waitForCommitted("…,É★♭1{|")
    }

    /// Typing a name in English after ":" (on the numbers page) shows matching emoji as candidates
    func testEmojiNameCompletionInFlick() {
        launch()
        app.buttons["ABC"].tap()
        app.buttons["☆123"].tap()
        waitForExistence("flick-7")
        flick("flick-7", dx: 40)
        waitForCommitted(":|")
        app.buttons["あいう"].tap()
        app.buttons["ABC"].tap()
        waitForExistence("flick-t")
        tapKey("t")
        flick("flick-g", dx: -40)
        flick("flick-g", dy: -40)
        waitForCommitted(":thi|")
        tapEmojiCandidate("🤔")
        waitForCommitted("🤔|")
    }
}

/// QWERTY (suite ui)
final class KeyboardQwertyUITests: KeyboardUITestCase {
    private func launchQwerty(before: String = "") {
        launch(before: before, settings: ["LAYOUT": "qwerty"], waitFor: "key-q")
    }

    func testRomaji() {
        launch(settings: ["ROMAJI": "1"])
        // Flick → English → romaji
        element("globe").tap()
        waitForExistence("flick-.")
        element("globe").tap()
        waitForExistence("key-ー")
        for key in ["r", "a"] { element("key-\(key)").tap() }
        element("key-ー").tap()
        for key in ["m", "e", "n"] { element("key-\(key)").tap() }
        waitForMarked("らーめn")
        element("flick-、").tap()
        waitForMarked("らーめん、")
        element("return").tap()
        waitForCommitted("らーめん、|")
        element("globe").tap()
        waitForExistence("flick-あ")
        element("globe").tap()
        waitForExistence("flick-.")
        element("key-a").tap()
        waitForCommitted("らーめん、a|")
    }

    func testGlobeTapTogglesLayout() {
        launch()
        element("globe").tap()
        waitForExistence("key-q")
        element("globe").tap()
        waitForExistence("flick-あ")
    }

    func testTypingLettersAndTappingCompletion() {
        launchQwerty()
        element("key-h").tap()
        element("key-e").tap()
        element("key-l").tap()
        waitForCommitted("hel|")
        let candidate = element("candidate-0")
        XCTAssertTrue(candidate.waitForExistence(timeout: 15), "補完が出ない")
        let word = candidate.label
        candidate.tap()
        waitForCommitted("\(word) |")
        // A "." after completion goes in after removing the space
        element("flick-.").tap()
        waitForCommitted("\(word).|")
    }

    func testShiftUppercasesOneLetter() {
        launchQwerty()
        element("shift").tap()
        waitForExistence("key-H")
        element("key-H").tap()
        waitForExistence("key-i")
        element("key-i").tap()
        waitForCommitted("Hi|")
    }

    func testNumberRowTypesDigitsWhenTurnedOn() {
        launch(settings: ["LAYOUT": "qwerty", "QWERTY_NUMBER_ROW": "1"], waitFor: "key-1")
        element("key-q").tap()
        element("key-1").tap()
        element("key-0").tap()
        element("key-w").tap()
        waitForCommitted("q10w|")
    }

    func testTopRowFlickDownTypesDigitsWhenTurnedOn() {
        launch(settings: ["LAYOUT": "qwerty", "QWERTY_FLICK_DIGITS": "1"], waitFor: "key-q")
        element("key-q").tap()
        flick("key-w", dy: 40)
        flick("key-p", dy: 40)
        // Other directions still type the letter
        flick("key-e", dy: -40)
        waitForCommitted("q20e|")
    }

    func testLetterFlickUpTypesUppercaseWhenTurnedOn() {
        launch(settings: ["LAYOUT": "qwerty", "QWERTY_FLICK_UPPERCASE": "1"], waitFor: "key-h")
        flick("key-h", dy: -40)
        element("key-i").tap()
        // A key in the second and third rows also stays itself when flicked up (not the key above)
        flick("key-a", dy: -40)
        flick("key-m", dy: -40)
        // Sideways still types the letter
        flick("key-e", dx: 40)
        waitForCommitted("HiAMe|")
    }

    func testPeriodKeyFlicks() {
        launchQwerty()
        flick("flick-.", dx: -40)
        flick("flick-.", dy: -40)
        flick("flick-.", dy: 40)
        waitForCommitted(",:;|")
    }

    /// Symbols put on the letters' flicks in the settings, with one of the "." key's removed
    func testChosenFlickSymbols() {
        let symbols = #"{"qwerty/q/1": "@", "qwerty/g/3": "→", "qwerty/g/4": "x", "qwerty/./1": ""}"#
        launch(settings: ["LAYOUT": "qwerty", "FLICK_SYMBOLS": symbols, "FLICK_SYMBOL_HINTS": "1"], waitFor: "key-q")
        // The key at the left end, flicked toward the edge of the screen
        flick("key-q", dx: -18)
        flick("key-g", dx: 40)
        flick("key-g", dy: 40)
        element("key-g").tap()
        flick("flick-.", dx: -40)
        flick("flick-.", dy: 40)
        waitForCommitted("@→xg.;|")
    }

    func testEmojiNameCompletion() {
        launchQwerty()
        flick("flick-.", dy: -40)
        element("key-t").tap()
        element("key-h").tap()
        element("key-i").tap()
        waitForCommitted(":thi|")
        tapEmojiCandidate("🤔")
        waitForCommitted("🤔|")
    }

    func testNumberAndSymbolPages() {
        launchQwerty()
        app.buttons["123"].tap()
        waitForExistence("key-1")
        element("key-1").tap()
        waitForCommitted("1|")
        app.buttons["#+="].tap()
        // When the page changes to symbols, the key that switches pages becomes "123"
        XCTAssertTrue(app.buttons["123"].waitForExistence(timeout: 15), "記号のページに変わらない")
        waitForExistence("key-[")
        element("key-[").tap()
        waitForCommitted("1[|")
        app.buttons["ABC"].tap()
        waitForExistence("key-q")
    }

    /// The arrangement chosen in the settings: "+" and "-" swapped across the pages, and symbols added to flicks
    func testArrangedSymbolKeys() {
        let layout = #"{"0-1-0": ["+", "", "=", "", "*"], "1-0-8": ["-", "", "", "", ""], "1-0-9": ["=", "", "", "≠", ""]}"#
        launch(settings: ["LAYOUT": "qwerty", "SYMBOL_LAYOUT": layout], waitFor: "key-q")
        app.buttons["123"].tap()
        waitForExistence("key-+")
        element("key-+").tap()
        flick("key-+", dy: -40)
        flick("key-+", dy: 40)
        // A direction without a symbol enters the key's own
        flick("key-+", dx: 40)
        waitForCommitted("+=*+|")
        app.buttons["#+="].tap()
        waitForExistence("key--")
        element("key--").tap()
        // The key at the right end, flicked toward the edge of the screen (only a little more than that is left there)
        flick("key-=", dx: 18)
        waitForCommitted("+=*+-≠|")
    }

    func testEmojiPickerInsertsAndCloses() {
        launchQwerty()
        app.buttons["123"].tap()
        waitForExistence("emoji-open")
        element("emoji-open").tap()
        XCTAssertTrue(app.buttons["戻る"].waitForExistence(timeout: 15), "絵文字の一覧が出ない")
        let emoji = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'emoji-'")).firstMatch
        XCTAssertTrue(emoji.waitForExistence(timeout: 15))
        let text = String(emoji.identifier.dropFirst("emoji-".count))
        emoji.tap()
        waitForCommitted("\(text)|")
        app.buttons["戻る"].tap()
        waitForExistence("key-1")
    }

    func testReturnKeyInsertsNewline() {
        launchQwerty(before: "a")
        element("return").tap()
        waitForCommitted("a⏎|")
        app.buttons["space"].tap()
        waitForCommitted("a⏎ |")
    }
}

/// Snippets from long-pressing the globe key (suite ui)
final class KeyboardSnippetUITests: KeyboardUITestCase {
    /// Long-press the globe key, slide the finger, and release. dy is the vertical movement from the center of the globe key
    private func slideFromGlobe(dy: CGFloat) {
        let start = element("globe").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(
            forDuration: 0.6, thenDragTo: start.withOffset(CGVector(dx: 160, dy: dy)),
            withVelocity: 300, thenHoldForDuration: 0.3
        )
    }

    /// The list is bottom-aligned. At the same height as the globe key is the bottom (last) snippet
    func testSlideRightSelectsBottomSnippet() {
        launch(settings: ["SNIPPETS": "おはよう|ありがとう"])
        slideFromGlobe(dy: 0)
        waitForCommitted("ありがとう|")
        // It is a long press, so the layout does not switch
        XCTAssertTrue(element("flick-あ").exists)
    }

    func testSlideUpSelectsUpperSnippet() {
        launch(settings: ["SNIPPETS": "おはよう|ありがとう"])
        slideFromGlobe(dy: -38)
        waitForCommitted("おはよう|")
    }

    func testSnippetWithNewlineAndComposingText() {
        launch(settings: ["SNIPPETS": "1行目⏎2行目"])
        tapKey("あ")
        waitForMarked("あ")
        slideFromGlobe(dy: 0)
        waitForCommitted("あ1行目⏎2行目|")
        waitForMarked("")
    }

    /// Releasing over the globe key enters nothing
    func testReleasingOnGlobeInsertsNothing() {
        launch(settings: ["SNIPPETS": "おはよう"])
        let start = element("globe").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.8)
        XCTAssertFalse(wait(for: element("committed"), "label != %@", "C:|", timeout: 1))
        XCTAssertTrue(element("flick-あ").exists, "長押しで配列が切り替わった")
    }

    /// A category opens beside the list, and its snippet is entered by sliding on into it
    func testSlideIntoCategory() {
        launch(settings: ["SNIPPETS": "仕事>お世話に|仕事>以上です|おはよう"])
        let start = element("globe").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(
            forDuration: 0.6, thenDragTo: start.withOffset(CGVector(dx: 230, dy: -38)),
            withVelocity: 200, thenHoldForDuration: 0.3
        )
        waitForCommitted("お世話に|")
    }

    func testQwertyGlobeLongPressAlsoOpensSnippets() {
        launch(settings: ["SNIPPETS": "おはよう", "LAYOUT": "qwerty"], waitFor: "key-q")
        slideFromGlobe(dy: 0)
        waitForCommitted("おはよう|")
    }
}

/// The function keys in places chosen in the settings (suite ui)
final class KeyboardFunctionKeyUITests: KeyboardUITestCase {
    /// Both keyboards with the sides exchanged (FunctionKeyLayout.mirror)
    private static let mirrored = ##"{"flick": ["delete", "left", "space", "enter", "dismiss", "right", "switch", "globe"], "##
        + ##""qwerty": ["enter", "left", "right", "space", "dismiss", "globe", "switch"]}"##

    func testMirroredFlickTypesAndDeletes() {
        launch(settings: ["FUNCTION_KEY_LAYOUT": Self.mirrored])
        XCTAssertLessThan(element("delete").frame.maxX, element("flick-あ").frame.minX)
        XCTAssertGreaterThan(element("globe").frame.minX, element("flick-さ").frame.maxX)
        tapKey("あ")
        tapKey("か")
        waitForMarked("あか")
        element("delete").tap()
        waitForMarked("あ")
        app.buttons["確定"].tap()
        waitForCommitted("あ|")
        element("cursor-left").tap()
        waitForCommitted("|あ")
    }

    /// The snippet list opens to the left of a globe key on the right
    func testSnippetsOpenLeftOfTheGlobeOnTheRight() {
        launch(settings: ["FUNCTION_KEY_LAYOUT": Self.mirrored, "SNIPPETS": "おはよう|ありがとう"])
        let start = element("globe").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(
            forDuration: 0.6, thenDragTo: start.withOffset(CGVector(dx: -160, dy: -38)),
            withVelocity: 300, thenHoldForDuration: 0.3
        )
        waitForCommitted("おはよう|")
    }

    func testMirroredQwerty() {
        launch(settings: ["FUNCTION_KEY_LAYOUT": Self.mirrored, "LAYOUT": "qwerty"], waitFor: "key-q")
        XCTAssertLessThan(element("return").frame.maxX, element("cursor-left").frame.minX)
        XCTAssertLessThan(element("cursor-left").frame.maxX, element("cursor-right").frame.minX + 1)
        element("key-a").tap()
        element("return").tap()
        waitForCommitted("a⏎|")
        element("globe").tap()
        waitForExistence("flick-あ")
    }
}

/// Clipboard (suite ui)
final class KeyboardClipboardUITests: KeyboardUITestCase {
    func testClipboardButtonTypesClipboardText() {
        launch(before: "前", clipboard: "コピーした文字")
        let button = element("candidate-clipboard")
        XCTAssertTrue(button.waitForExistence(timeout: 15))
        button.tap()
        waitForCommitted("前コピーした文字|")
    }

    func testClipboardButtonIsHiddenWhileComposing() {
        launch(clipboard: "コピーした文字")
        XCTAssertTrue(element("candidate-clipboard").waitForExistence(timeout: 15))
        tapKey("あ")
        waitForMarked("あ")
        XCTAssertFalse(element("candidate-clipboard").exists)
    }
}

/// Width and placement on a wide screen (the inner screen of the iPhone Duo) (suite ui)
final class KeyboardWideLayoutUITests: KeyboardUITestCase {
    /// The test app shrinks a keyboard of HOST_WIDTH width to the screen width
    private let hostWidth: CGFloat = 620
    /// The margin beside the keys in the standard look (KeyMetrics.standard)
    private let margin: CGFloat = 6

    /// The area where the keyboard is placed, and the left and right edges of the area where the keys are laid out (screen coordinates)
    private func measure() -> (area: CGRect, left: CGFloat, right: CGFloat, description: String) {
        let area = element("keyboard-area").frame
        let left = element("dismiss").frame.minX
        let right = element("delete").frame.maxX
        let description = "範囲 \(area)、キーの左端 \(left)、右端 \(right)、画面 \(app.windows.firstMatch.frame)"
        return (area, left, right, description)
    }

    private func check(
        _ alignment: String, width: CGFloat = 440, offset: CGFloat, settings: [String: String] = [:], file: StaticString = #filePath, line: UInt = #line
    ) {
        launch(settings: settings.merging(["HOST_WIDTH": "\(Int(hostWidth))", "WIDE_ALIGNMENT": alignment]) { $1 })
        let (area, left, right, description) = measure()
        let scale = area.width / hostWidth
        // A keyboard narrowed to the width (with the margin on each side) is at the offset position
        XCTAssertEqual(right - left, (width - margin * 2) * scale, accuracy: 3, "幅が狭まっていない: \(description)", file: file, line: line)
        XCTAssertEqual(left - area.minX, (offset + margin) * scale, accuracy: 3, "寄せる位置が違う: \(description)", file: file, line: line)
    }

    func testLeading() {
        check("leading", offset: 0)
    }

    func testCenter() {
        check("center", offset: (620 - 440) / 2)
    }

    func testTrailing() {
        check("trailing", offset: 620 - 440)
    }

    /// The width chosen in the settings
    func testChosenWidth() {
        check("trailing", width: 540, offset: 620 - 540, settings: ["WIDE_WIDTH": "540"])
    }

    /// The space between the two sides chosen in the settings: each keyboard has its own
    func testBothSidesGap() {
        let settings = ["HOST_WIDTH": "790", "WIDE_ALIGNMENT": "both", "SIDE_GAP": "250", "QWERTY_SIDE_GAP": "50"]
        // Where the right side starts, by its leftmost key: after the left side (half of the rest) and the space.
        // (The rows of QWERTY's left side end at different places, so it is not measured from there)
        func start(of first: String) -> CGFloat {
            let area = element("keyboard-area").frame
            return (key(first, in: "keys-right").frame.minX - area.minX) / (area.width / 790) - margin
        }
        launch(settings: settings)
        XCTAssertEqual(start(of: "dismiss"), (790 - 250) / 2 + 250, accuracy: 6)
        launch(settings: settings.merging(["LAYOUT": "qwerty"]) { $1 }, waitFor: "key-q")
        XCTAssertEqual(start(of: "key-y"), (790 - 50) / 2 + 50, accuracy: 6)
    }

    /// The candidates beside the keys: tapping one, and typing on with one selected by "convert"
    func testCandidatesBesideTheKeys() {
        launch(settings: ["HOST_WIDTH": "790", "WIDE_ALIGNMENT": "candidatesRight"])
        let area = element("keyboard-area").frame
        element("flick-あ").tap()
        waitForMarked("あ")
        let first = key("candidate-0", in: "candidate-list")
        XCTAssertTrue(first.waitForExistence(timeout: 30), "候補が横に出ない")
        XCTAssertGreaterThan(first.frame.minX, element("delete").frame.maxX, "候補がキーの右にない")
        XCTAssertLessThanOrEqual(first.frame.maxX, area.maxX)
        XCTAssertGreaterThan(first.frame.minY, element("candidate-list").frame.minY + 1, "上の余白が切れて、キーより上にずれる")
        let text = first.label
        first.tap()
        waitForCommitted("\(text)|")

        element("flick-あ").tap()
        waitForMarked("あ")
        app.buttons["変換"].firstMatch.tap()
        XCTAssertTrue(element("flick-か").isHittable, "候補を選んでいる間に、キーが隠れる")
        element("flick-か").tap()
        waitForMarked("か")
    }

    private func key(_ identifier: String, in side: String) -> XCUIElement {
        element(side).descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// All the flick keys on each side, and both sides type into the same composition
    func testBothSidesFlick() {
        launch(settings: ["HOST_WIDTH": "790", "WIDE_ALIGNMENT": "both"])
        let area = element("keyboard-area").frame
        let scale = area.width / 790
        let (left, right) = (key("flick-あ", in: "keys-left"), key("flick-あ", in: "keys-right"))
        XCTAssertEqual(right.frame.minX - left.frame.minX, (790 - 320) * scale, accuracy: 3)
        XCTAssertEqual(key("delete", in: "keys-right").frame.maxX, area.maxX - margin * scale, accuracy: 3)
        left.tap()
        waitForMarked("あ")
        key("flick-か", in: "keys-right").tap()
        waitForMarked("あか")
        key("delete", in: "keys-left").tap()
        waitForMarked("あ")
    }

    /// The right globe key's snippet list opens on the right side
    func testBothSidesSnippetOnTheRight() {
        launch(settings: ["HOST_WIDTH": "790", "WIDE_ALIGNMENT": "both", "SNIPPETS": "おはよう"])
        let start = key("globe", in: "keys-right").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.6, thenDragTo: start.withOffset(CGVector(dx: 70, dy: 0)))
        waitForCommitted("おはよう|")
    }

    /// QWERTY is split: each letter is on one side only
    func testBothSidesQwerty() {
        launch(
            settings: ["HOST_WIDTH": "790", "WIDE_ALIGNMENT": "both", "LAYOUT": "qwerty", "QWERTY_NUMBER_ROW": "1"],
            waitFor: "key-q"
        )
        XCTAssertFalse(key("key-y", in: "keys-left").exists)
        XCTAssertFalse(key("key-t", in: "keys-right").exists)
        key("key-g", in: "keys-left").tap()
        key("key-o", in: "keys-right").tap()
        key("key-7", in: "keys-right").tap()
        waitForCommitted("go7|")
        app.buttons["123"].firstMatch.tap()
        XCTAssertTrue(key("key-@", in: "keys-right").waitForExistence(timeout: 30))
        key("key-!", in: "keys-left").tap()
        key("key-'", in: "keys-right").tap()
        waitForCommitted("go7!'|")
    }

    /// The symbols arranged in the settings, with their flicks, are on the halves too
    func testBothSidesArrangedSymbols() {
        let layout = ##"{"0-1-0": ["+", "", "=", "", ""], "0-1-7": ["*", "", "", "", "#"]}"##
        launch(
            settings: ["HOST_WIDTH": "790", "WIDE_ALIGNMENT": "both", "LAYOUT": "qwerty", "SYMBOL_LAYOUT": layout],
            waitFor: "key-q"
        )
        app.buttons["123"].firstMatch.tap()
        waitForExistence("key-+")
        key("key-+", in: "keys-left").tap()
        flick("key-+", dy: -40)
        key("key-*", in: "keys-right").tap()
        flick("key-*", dy: 40)
        waitForCommitted("+=*#|")
    }

    /// The outer screen of the iPhone Duo (466pt)
    private func checkOuter(
        _ settings: [String: String], width: CGFloat, offset: CGFloat, file: StaticString = #filePath, line: UInt = #line
    ) {
        launch(settings: settings.merging(["HOST_WIDTH": "466"]) { $1 })
        let (area, left, right, description) = measure()
        let scale = area.width / 466
        XCTAssertEqual(right - left, (width - margin * 2) * scale, accuracy: 3, "幅が違う: \(description)", file: file, line: line)
        XCTAssertEqual(left - area.minX, (offset + margin) * scale, accuracy: 3, "寄せる位置が違う: \(description)", file: file, line: line)
    }

    /// Nothing chosen: the full width, even with a position chosen for wide screens
    func testOuterScreenIsFullWidthByDefault() {
        checkOuter(["WIDE_ALIGNMENT": "trailing"], width: 466, offset: 0)
    }

    func testOuterScreenLeading() {
        checkOuter(["OUTER_ALIGNMENT": "leading"], width: 400, offset: 0)
    }

    func testOuterScreenCenter() {
        checkOuter(["OUTER_ALIGNMENT": "center", "OUTER_WIDTH": "340"], width: 340, offset: 63)
    }

    /// Moved to the right: a candidate and a snippet can be chosen there too
    func testOuterScreenTrailing() {
        checkOuter(["OUTER_ALIGNMENT": "trailing", "SNIPPETS": "おはよう"], width: 400, offset: 66)
        let start = element("globe").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.6, thenDragTo: start.withOffset(CGVector(dx: 70, dy: 0)))
        waitForCommitted("おはよう|")
        tapKey("あ")
        waitForMarked("あ")
        let candidate = element("candidate-0")
        XCTAssertTrue(candidate.waitForExistence(timeout: 30), "候補が出ない")
        XCTAssertGreaterThanOrEqual(candidate.frame.minX, element("dismiss").frame.minX - 1, "候補がキーの幅からはみ出している")
        candidate.tap()
        waitForMarked("")
    }

    /// QWERTY has its own position and width
    func testOuterScreenQwertyHasItsOwnWidth() {
        launch(
            settings: [
                "HOST_WIDTH": "466", "LAYOUT": "qwerty", "OUTER_ALIGNMENT": "leading", "OUTER_WIDTH": "340",
                "QWERTY_OUTER_ALIGNMENT": "trailing", "QWERTY_OUTER_WIDTH": "430",
            ],
            waitFor: "key-q"
        )
        let area = element("keyboard-area").frame
        let scale = area.width / 466
        XCTAssertEqual(element("key-q").frame.minX - area.minX, (36 + margin) * scale, accuracy: 3)
        XCTAssertEqual(area.maxX - element("key-p").frame.maxX, margin * scale, accuracy: 3)
    }

    /// At widths of 440pt or less, it fills the whole placed area regardless of the placement setting
    func testNarrowScreenIgnoresAlignment() {
        launch(settings: ["HOST_WIDTH": "400", "WIDE_ALIGNMENT": "trailing", "OUTER_ALIGNMENT": "trailing", "OUTER_WIDTH": "340"])
        let (area, left, right, description) = measure()
        let scale = area.width / 400
        XCTAssertEqual(left - area.minX, margin * scale, accuracy: 2, description)
        XCTAssertEqual(area.maxX - right, margin * scale, accuracy: 2, description)
    }
}

/// The row of syntax keys, in a field that asks for Markdown (suite ui)
final class KeyboardSyntaxRowUITests: KeyboardUITestCase {
    func testTapAndFlickTypeSyntax() {
        launch(settings: ["SYNTAX": "markdown"])
        element("syntax-emphasis").tap()
        waitForCommitted("**|**")
        // The row moves the keys down, not onto each other
        XCTAssertLessThanOrEqual(element("syntax-emphasis").frame.maxY, element("flick-あ").frame.minY)
        tapKey("あ")
        waitForMarked("あ")
        app.buttons["確定"].firstMatch.tap()
        waitForCommitted("**あ|**")
        flick("syntax-list", dx: -40)
        waitForCommitted("1. **あ|**")
    }

    func testNoRowInOtherFields() {
        launch()
        XCTAssertFalse(element("syntax-emphasis").exists, "Markdownの欄でないのに記法キーが出ている")
    }
}

/// How the keys look (standard / flat / outline): the gaps between keys, and that typing works the same (suite ui)
final class KeyboardKeyStyleUITests: KeyboardUITestCase {
    private func gaps(_ left: String, _ right: String, _ below: String) -> (x: CGFloat, y: CGFloat, description: String) {
        let (a, b, c) = (element(left).frame, element(right).frame, element(below).frame)
        return (b.minX - a.maxX, c.minY - a.maxY, "\(left) \(a)、\(right) \(b)、\(below) \(c)")
    }

    func testStandardKeysHaveGaps() {
        launch()
        let (x, y, description) = gaps("flick-あ", "flick-か", "flick-た")
        XCTAssertEqual(x, 7, accuracy: 1, description)
        XCTAssertEqual(y, 7, accuracy: 1, description)
    }

    func testFlatKeysHaveGaps() {
        launch(settings: ["KEY_STYLE": "flat"])
        let (x, y, description) = gaps("flick-あ", "flick-か", "flick-た")
        XCTAssertEqual(x, 6, accuracy: 1, description)
        XCTAssertEqual(y, 6, accuracy: 1, description)
    }

    func testOutlineTypesAndFlicks() {
        launch(settings: ["KEY_STYLE": "outline"])
        tapKey("あ")
        flick("flick-か", dx: -40)
        flick("flick-さ", dy: 40)
        waitForMarked("あきそ")
    }

    /// See-through keys over a photo still take touches, and the panel over the keys opens
    func testThemeWithPhotoTypes() {
        launch(settings: ["THEME": "ice", "THEME_PHOTO": "1"])
        tapKey("あ")
        flick("flick-か", dx: -40)
        waitForMarked("あき")
        app.buttons["変換"].firstMatch.tap()
        XCTAssertTrue(element("panel-candidate-0").waitForExistence(timeout: 15), "候補の一覧が出ない")
    }

    func testFlatQwertyTypes() {
        launch(settings: ["KEY_STYLE": "flat", "LAYOUT": "qwerty"], waitFor: "key-q")
        let (x, _, description) = gaps("key-q", "key-w", "key-a")
        XCTAssertEqual(x, 6, accuracy: 1, description)
        element("key-h").tap()
        element("key-i").tap()
        waitForCommitted("hi|")
    }
}
