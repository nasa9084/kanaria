import SwiftUI
import XCTest
@testable import KeyboardTestHost

/// The switch key (Japanese → English → Numbers) and the globe key (flick ⇄ QWERTY)
final class ModeSwitchTests: KeyboardStateTestCase {
    func testFlickCyclesKanaEnglishNumber() {
        XCTAssertEqual(state.tab, .kana)
        XCTAssertEqual(state.nextTab.title, "ABC")
        state.switchTab()
        XCTAssertEqual(state.tab, .english)
        XCTAssertEqual(state.nextTab.title, "☆123")
        state.switchTab()
        XCTAssertEqual(state.tab, .number)
        XCTAssertEqual(state.nextTab.title, "あいう")
        state.switchTab()
        XCTAssertEqual(state.tab, .kana)
    }

    func testSwitchTabCommitsComposingText() {
        type("あ")
        state.switchTab()
        XCTAssertEqual(proxy.committed, "あ")
        XCTAssertFalse(state.isComposing)
    }

    func testToggleLayoutGoesToQwertyEnglishAndIsRemembered() {
        state.toggleLayout()
        XCTAssertEqual(state.layout, .qwerty)
        XCTAssertEqual(state.tab, .english)
        // The next keyboard opened also starts in QWERTY (English)
        let next = KeyboardState()
        XCTAssertEqual(next.layout, .qwerty)
        XCTAssertEqual(next.tab, .english)
        state.toggleLayout()
        XCTAssertEqual(state.layout, .flick)
        XCTAssertEqual(state.tab, .kana)
        XCTAssertEqual(KeyboardState().layout, .flick)
    }

    func testQwertyHasNoKanaTab() {
        state.toggleLayout()
        state.switchTab()
        XCTAssertEqual(state.tab, .number)
        state.switchTab()
        XCTAssertEqual(state.tab, .english)
    }

    func testToggleLayoutCommitsComposingText() {
        type("か")
        state.toggleLayout()
        XCTAssertEqual(proxy.committed, "か")
    }

    func testSymbolPageTogglesAndResetsOnTabSwitch() {
        state.toggleLayout()
        state.switchTab()
        XCTAssertEqual(state.symbolPage, 0)
        state.toggleSymbolPage()
        XCTAssertEqual(state.symbolPage, 1)
        state.toggleSymbolPage()
        XCTAssertEqual(state.symbolPage, 0)
        state.toggleSymbolPage()
        state.switchTab()
        state.switchTab()
        XCTAssertEqual(state.symbolPage, 0)
    }

    func testDismissKeyCommitsComposingText() {
        type("あ")
        state.dismissKeyboard()
        XCTAssertEqual(proxy.committed, "あ")
        XCTAssertFalse(state.isComposing)
    }
}

/// Shift (capitalize only one character / stay capitalized)
final class ShiftTests: KeyboardStateTestCase {
    func testShiftCycles() {
        XCTAssertEqual(state.shift, .off)
        state.toggleShift()
        XCTAssertEqual(state.shift, .once)
        state.toggleShift()
        XCTAssertEqual(state.shift, .locked)
        state.toggleShift()
        XCTAssertEqual(state.shift, .off)
    }

    func testFlickEnglishSingleShiftReleasesAfterOneLetter() {
        state.switchTab()
        state.toggleShift()
        // Uppercase is applied on the key side (while shifted the key's characters are uppercase)
        state.inputFlickEnglish("A")
        XCTAssertEqual(state.shift, .off)
        state.inputFlickEnglish("b")
        XCTAssertEqual(proxy.before, "Ab")
    }

    func testFlickEnglishCapsLockStays() {
        state.switchTab()
        state.toggleShift()
        state.toggleShift()
        state.inputFlickEnglish("A")
        state.inputFlickEnglish("B")
        XCTAssertEqual(state.shift, .locked)
    }

    func testQwertySingleShiftUppercasesOneLetter() {
        state.toggleLayout()
        state.toggleShift()
        state.inputQwerty("h")
        state.inputQwerty("i")
        XCTAssertEqual(proxy.before, "Hi")
        XCTAssertEqual(state.shift, .off)
    }

    func testQwertyCapsLockUppercasesAll() {
        state.toggleLayout()
        state.toggleShift()
        state.toggleShift()
        state.inputQwerty("o")
        state.inputQwerty("k")
        XCTAssertEqual(proxy.before, "OK")
        XCTAssertEqual(state.shift, .locked)
    }

    func testSwitchingTabResetsShift() {
        state.switchTab()
        state.toggleShift()
        state.switchTab()
        XCTAssertEqual(state.shift, .off)
    }
}

/// QWERTY English word completion
final class EnglishCompletionTests: KeyboardStateTestCase {
    override func setUp() async throws {
        try await super.setUp()
        state.toggleLayout()
    }

    private func typeQwerty(_ text: String) {
        for character in text {
            state.inputQwerty(String(character))
        }
    }

    func testCompletionsAppearWhileTypingAWord() {
        typeQwerty("hel")
        XCTAssertFalse(state.barItems.isEmpty, "「hel」の補完が出ない")
        XCTAssertFalse(state.barItems.contains("hel"))
    }

    func testTappingCompletionReplacesWordAndAddsSpace() {
        proxy.reset(before: "say ")
        typeQwerty("hel")
        guard let completion = state.barItems.first else { return XCTFail("補完が出ない") }
        state.tapBarItem(0)
        XCTAssertEqual(proxy.before, "say \(completion) ")
        XCTAssertTrue(state.barItems.isEmpty)
    }

    func testPunctuationAfterCompletionRemovesTheSpace() {
        typeQwerty("hel")
        guard let completion = state.barItems.first else { return XCTFail("補完が出ない") }
        state.tapBarItem(0)
        state.inputQwerty(".")
        XCTAssertEqual(proxy.before, "\(completion).")
    }

    /// The cursor was moved by tapping in the text field: the completion must not delete the text there
    func testTappingCompletionAfterTheCursorMovedChangesNothing() {
        typeQwerty("hel")
        XCTAssertFalse(state.barItems.isEmpty)
        proxy.reset(before: "abc def", after: " hel")
        state.tapBarItem(0)
        XCTAssertEqual(proxy.before, "abc def")
        XCTAssertEqual(proxy.after, " hel")
        XCTAssertTrue(state.barItems.isEmpty)
    }

    func testPunctuationAfterTheCursorMovedKeepsTheTextBefore() {
        typeQwerty("hel")
        guard state.barItems.first != nil else { return XCTFail("補完が出ない") }
        state.tapBarItem(0)
        proxy.reset(before: "abc")
        state.inputQwerty(".")
        XCTAssertEqual(proxy.before, "abc.")
    }

    func testCompletionsFollowCapitalization() {
        state.toggleShift()
        typeQwerty("hel")
        XCTAssertFalse(state.barItems.isEmpty)
        for item in state.barItems {
            XCTAssertEqual(item.first.map { $0.isUppercase }, true, "大文字で始まらない: \(item)")
        }
    }

    func testDeleteShortensWord() {
        typeQwerty("hello")
        state.delete()
        XCTAssertEqual(proxy.before, "hell")
        XCTAssertFalse(state.barItems.isEmpty)
    }

    func testNoCompletionsInFlickEnglish() {
        state.toggleLayout()
        state.switchTab()
        state.inputFlickEnglish("h")
        state.inputFlickEnglish("e")
        XCTAssertTrue(state.barItems.isEmpty)
    }
}

/// Showing emoji with ":name"
final class EmojiNameTests: KeyboardStateTestCase {
    private func typeDirect(_ text: String) {
        for character in text {
            state.inputDirect(String(character))
        }
    }

    func testColonAndNameShowsMatchingEmoji() {
        proxy.reset(before: "ok ")
        typeDirect(":thi")
        guard let index = state.barItems.firstIndex(where: { $0.hasPrefix("🤔") }) else {
            return XCTFail("「:thi」で 🤔 が出ない: \(state.barItems.prefix(5))")
        }
        state.tapBarItem(index)
        XCTAssertEqual(proxy.before, "ok 🤔")
        XCTAssertTrue(state.barItems.isEmpty)
    }

    func testTappingEmojiAfterTheCursorMovedChangesNothing() {
        typeDirect(":thi")
        guard let index = state.barItems.firstIndex(where: { $0.hasPrefix("🤔") }) else {
            return XCTFail("「:thi」で 🤔 が出ない")
        }
        proxy.reset(before: "abc def")
        state.tapBarItem(index)
        XCTAssertEqual(proxy.before, "abc def")
        XCTAssertTrue(state.barItems.isEmpty)
    }

    func testOneCharacterNameShowsNothingYet() {
        typeDirect(":t")
        XCTAssertTrue(state.barItems.isEmpty)
    }

    func testTimeDoesNotShowEmoji() {
        typeDirect("12:30")
        XCTAssertTrue(state.barItems.isEmpty)
    }

    func testClosingColonEndsName() {
        typeDirect(":smile:")
        XCTAssertTrue(state.barItems.isEmpty)
    }

    func testDeletingBackToColonAndRetyping() {
        typeDirect(":th")
        state.delete()
        XCTAssertTrue(state.barItems.isEmpty)
        typeDirect("hi")
        XCTAssertTrue(state.barItems.contains { $0.hasPrefix("🤔") })
    }

    /// In flick, ":" is on the numbers page, so the name input continues even when moving between pages
    func testNameContinuesAcrossTabSwitch() {
        state.switchTab()
        state.switchTab()
        state.inputDirect(":")
        state.switchTab()
        state.switchTab()
        for letter in ["t", "h", "i"] {
            state.inputFlickEnglish(letter)
        }
        XCTAssertTrue(state.barItems.contains { $0.hasPrefix("🤔") })
    }

    func testEmojiFromPickerIsRememberedAsRecent() {
        state.openEmoji()
        XCTAssertTrue(state.isEmojiVisible)
        state.inputEmoji("🤔")
        XCTAssertEqual(proxy.before, "🤔")
        state.closeEmoji()
        XCTAssertFalse(state.isEmojiVisible)
        // The next time the list is opened it starts from "Recently used"
        let model = EmojiModel()
        model.open()
        XCTAssertEqual(model.category, .recent)
        XCTAssertEqual(model.emojis.first, "🤔")
    }

    func testOpeningEmojiCommitsComposingText() {
        type("あ")
        state.openEmoji()
        XCTAssertEqual(proxy.committed, "あ")
        XCTAssertFalse(state.isComposing)
    }
}

/// Settings changed in the app, and snippets
@MainActor
final class KeyboardSettingsTests: KeyboardStateTestCase {
    override func tearDown() async throws {
        KeyboardSettings.accentColor = KeyboardSettings.defaultAccentColor
        KeyboardSettings.wideAlignment = .center
        KeyboardSettings.qwertyWideAlignmentIfSet = nil
        KeyboardSettings.wideWidth = KeyboardSettings.defaultWideWidth
        KeyboardSettings.qwertyWideWidthIfSet = nil
        KeyboardSettings.sideGap = KeyboardSettings.defaultSideGap
        KeyboardSettings.qwertySideGapIfSet = nil
        KeyboardSettings.outerAlignment = .stretch
        KeyboardSettings.qwertyOuterAlignmentIfSet = nil
        KeyboardSettings.outerWidth = KeyboardSettings.defaultOuterWidth
        KeyboardSettings.qwertyOuterWidthIfSet = nil
        KeyboardSettings.deleteFlickDistance = KeyboardSettings.defaultDeleteFlickDistance
        KeyboardSettings.keyStyle = .standard
        SnippetStore.save([])
        try await super.tearDown()
    }

    /// Only once bought, and back to the standard colors after a refund
    func testReloadSettingsPicksUpTheme() {
        defer {
            KeyboardSettings.themeID = nil
            PaidFeatures.unlocked = []
        }
        KeyboardSettings.themeID = "sakura"
        state.reloadSettings()
        XCTAssertNil(state.theme)
        PaidFeatures.unlocked = [.springThemes]
        state.reloadSettings()
        XCTAssertEqual(state.theme?.id, "sakura")
        PaidFeatures.unlocked = []
        state.reloadSettings()
        XCTAssertNil(state.theme)
    }

    /// A theme changes the colors and keeps the look's shapes
    func testThemeChangesOnlyColors() throws {
        let theme = try XCTUnwrap(KeyboardTheme.presets.first { $0.id == "sakura" })
        for style in KeyboardSettings.KeyStyle.allCases {
            let plain = KeyMetrics(style: style)
            XCTAssertEqual(KeyMetrics(style: style, theme: nil, isDark: false), plain)
            let themed = KeyMetrics(style: style, theme: theme, isDark: false)
            XCTAssertEqual(themed.normalColor, Color(hex: theme.light.key).opacity(1))
            XCTAssertEqual(themed.spacing, plain.spacing)
            XCTAssertEqual(themed.cornerRadius, plain.cornerRadius)
            XCTAssertEqual(themed.borderWidth, plain.borderWidth)
            XCTAssertNotEqual(themed, KeyMetrics(style: style, theme: theme, isDark: true))
        }
    }

    /// Without a background, the candidates and the panels keep the system's colors
    func testThemeWithoutBackgroundColorsOnlyTheKeys() throws {
        var theme = try XCTUnwrap(KeyboardTheme.presets.first { $0.id == "sakura" })
        theme.hasBackground = false
        for style in KeyboardSettings.KeyStyle.allCases {
            let plain = KeyMetrics(style: style)
            let themed = KeyMetrics(style: style, theme: theme, isDark: false)
            XCTAssertEqual(themed.normalColor, Color(hex: theme.light.key).opacity(1))
            XCTAssertEqual(themed.backgroundTextColor, plain.backgroundTextColor)
            XCTAssertEqual(themed.panelColor, plain.panelColor)
            XCTAssertEqual(themed.panelItemColor, plain.panelItemColor)
        }
    }

    func testReloadSettingsPicksUpKeyStyle() {
        XCTAssertEqual(state.keyStyle, .standard)
        let height = state.keyboardHeight
        KeyboardSettings.keyStyle = .outline
        state.reloadSettings()
        XCTAssertEqual(state.keyStyle, .outline)
        XCTAssertEqual(KeyMetrics(style: state.keyStyle), .outline)
        // The keyboard keeps its height; the keys fill the space left by the gaps
        XCTAssertEqual(state.keyboardHeight, height)
    }

    func testKeyMetrics() {
        // Standard: soft shadow, and a pressed key shrinks a little
        XCTAssertEqual(KeyMetrics.standard.shadow, .soft)
        XCTAssertLessThan(KeyMetrics.standard.pressedScale, 1)
        XCTAssertEqual(KeyMetrics.standard.borderWidth, 0)
        // Flat: no shadow, no line, no shrinking
        XCTAssertEqual(KeyMetrics.flat.shadow, .none)
        XCTAssertEqual(KeyMetrics.flat.borderWidth, 0)
        XCTAssertEqual(KeyMetrics.flat.pressedScale, 1)
        // Outline: a line instead of a shadow
        XCTAssertEqual(KeyMetrics.outline.shadow, .none)
        XCTAssertGreaterThan(KeyMetrics.outline.borderWidth, 0)
        // Outline: a pressed key takes the keyboard's color (not a fixed blue); the others do not tint
        XCTAssertTrue(KeyMetrics.outline.tintsPressedKey)
        XCTAssertFalse(KeyMetrics.standard.tintsPressedKey)
        XCTAssertFalse(KeyMetrics.flat.tintsPressedKey)
        // Its unfilled function keys are still not fully transparent, or touches off the label do not arrive on a real keyboard
        XCTAssertNotEqual(KeyMetrics.outline.functionColor, .clear)
        XCTAssertEqual(KeyMetrics.standard.keyWidth(in: 100, count: 5), (100 - 28) / 5)
        XCTAssertEqual(KeyMetrics.flat.keyWidth(in: 100, count: 5), (100 - 24) / 5)
        for metrics in [KeyMetrics.standard, .flat, .outline] {
            XCTAssertEqual(metrics.arrowSpacing, 1)
        }
        XCTAssertEqual(KeyMetrics(style: .flat), .flat)
        XCTAssertNotEqual(KeyMetrics.flat, .outline)
    }

    /// The flick display extends onto the neighboring key, which is one key and one gap away in the chosen look
    func testFlickBubbleCellLandsOnNeighborKey() {
        let frame = CGRect(x: 100, y: 100, width: 60, height: 50)
        let preview = { (direction: Int) in FlickPreview(frame: frame, direction: direction, text: "") }
        XCTAssertEqual(FlickBubble.targetCell(preview(1), spacing: 6).minX, 34)
        XCTAssertEqual(FlickBubble.targetCell(preview(3), spacing: 0).minX, 160)
        XCTAssertEqual(FlickBubble.targetCell(preview(4), spacing: 0).minY, 150)
        XCTAssertEqual(FlickBubble.targetCell(preview(2), spacing: 6).minY, 44)
        XCTAssertEqual(FlickBubble.targetCell(preview(0), spacing: 0), frame)
    }

    /// A key at the edge flicked outward shows the character over itself, not off the screen
    func testFlickBubbleStaysInsideTheKeyboard() {
        let left = CGRect(x: 6, y: 100, width: 30, height: 50)
        let right = CGRect(x: 354, y: 100, width: 30, height: 50)
        func cell(_ frame: CGRect, _ direction: Int) -> CGRect {
            FlickBubble.targetCell(FlickPreview(frame: frame, direction: direction, text: "x"), spacing: 7, keyboardWidth: 390)
        }
        XCTAssertEqual(cell(left, 1), left)
        XCTAssertEqual(cell(right, 3), right)
        XCTAssertEqual(cell(left, 3).minX, 43)
        XCTAssertEqual(cell(right, 1).minX, 317)
    }

    func testReloadSettingsPicksUpSymbolLayout() {
        defer { KeyboardSettings.symbolLayout = SymbolLayout() }
        XCTAssertEqual(state.symbolLayout, SymbolLayout())
        var layout = SymbolLayout()
        layout.swap(.init(page: 0, row: 1, column: 0), .init(page: 1, row: 0, column: 8))
        KeyboardSettings.symbolLayout = layout
        state.reloadSettings()
        XCTAssertEqual(state.symbolLayout[.init(page: 0, row: 1, column: 0)].center, "+")
    }

    func testReloadSettingsPicksUpFlickSymbols() {
        defer {
            KeyboardSettings.flickSymbols = FlickSymbols()
            KeyboardSettings.flickSymbolHints = false
        }
        XCTAssertFalse(state.flickSymbolHints)
        KeyboardSettings.flickSymbols = FlickSymbols(changes: ["kana/や/1": "("])
        KeyboardSettings.flickSymbolHints = true
        state.reloadSettings()
        XCTAssertEqual(state.flickSymbols.labels(["や", "「", "ゆ", "」", "よ"], page: .kana)[1], "(")
        XCTAssertTrue(state.flickSymbolHints)
    }

    func testReloadSettingsPicksUpFunctionKeyLayout() {
        defer { KeyboardSettings.functionKeyLayout = FunctionKeyLayout() }
        XCTAssertEqual(state.functionKeyLayout, FunctionKeyLayout())
        var layout = FunctionKeyLayout()
        layout.mirror(.flick)
        KeyboardSettings.functionKeyLayout = layout
        state.reloadSettings()
        XCTAssertEqual(state.functionKeyLayout, layout)
    }

    func testReloadSettingsPicksUpAccentAndAlignment() {
        KeyboardSettings.accentColor = "34C759"
        KeyboardSettings.wideAlignment = .trailing
        state.reloadSettings()
        XCTAssertEqual(state.accent, Color(hex: "34C759"))
        XCTAssertEqual(state.wideAlignment, .trailing)
    }

    func testHexColorFallsBackToBlue() {
        XCTAssertEqual(Color(hex: "zz"), Color(hex: "3478F6"))
        XCTAssertEqual(Color(hex: "FF0000"), Color(red: 1, green: 0, blue: 0))
    }

    func testDeleteFlickDistanceDefaultsWhenUnset() {
        KeyboardSettings.deleteFlickDistance = 0
        XCTAssertEqual(KeyboardSettings.deleteFlickDistance, KeyboardSettings.defaultDeleteFlickDistance)
        KeyboardSettings.deleteFlickDistance = 64
        XCTAssertEqual(KeyboardSettings.deleteFlickDistance, 64)
    }

    func testBothSidesWidth() {
        // The iPhone Duo's inner screen: two sides of a thumb's reach, empty in the middle
        XCTAssertEqual(KeyboardView.sideWidth(in: 790, gap: CGFloat(KeyboardSettings.defaultSideGap)), 320)
        // Every space that can be chosen fits there
        XCTAssertEqual(KeyboardView.sideWidth(in: 790, gap: 30), 380)
        XCTAssertEqual(KeyboardView.sideWidth(in: 790, gap: 300), 245)
        // On a narrower screen the space shrinks before the keys get too narrow, and the sides still do not touch
        XCTAssertEqual(KeyboardView.sideWidth(in: 601, gap: 300), 240)
        XCTAssertLessThan(KeyboardView.minSideWidth * 2, KeyboardView.wideThreshold)
        XCTAssertFalse(KeyboardSettings.WideAlignment.both.isNarrowed)
        XCTAssertFalse(KeyboardSettings.WideAlignment.stretch.isNarrowed)
        XCTAssertTrue(KeyboardSettings.WideAlignment.trailing.isNarrowed)
    }

    /// With two thumbs, the next key is pressed before the previous one is released: each keeps its own display
    func testFlickDisplaysOfTwoKeysAreIndependent() {
        let model = FlickModel()
        let (left, right) = (NSObject(), NSObject())
        let preview = { (text: String) in FlickPreview(frame: .zero, direction: 0, text: text) }
        model.update(preview("あ"), for: left)
        model.update(preview("か"), for: right)
        model.update(preview("い"), for: left)
        XCTAssertEqual(model.entries.map(\.preview.text), ["い", "か"])
        model.update(nil, for: left)
        XCTAssertEqual(model.entries.map(\.preview.text), ["か"])
        model.update(nil, for: left)
        model.update(nil, for: right)
        XCTAssertTrue(model.entries.isEmpty)
    }

    func testWideAlignmentMapping() {
        XCTAssertEqual(KeyboardSettings.WideAlignment.leading.alignment, .leading)
        XCTAssertEqual(KeyboardSettings.WideAlignment.center.alignment, .center)
        XCTAssertEqual(KeyboardSettings.WideAlignment.trailing.alignment, .trailing)
    }

    func testQwertyAlignmentFollowsFlickUntilChosen() {
        KeyboardSettings.wideAlignment = .trailing
        XCTAssertNil(KeyboardSettings.qwertyWideAlignmentIfSet)
        XCTAssertEqual(KeyboardSettings.qwertyWideAlignment, .trailing)
        KeyboardSettings.qwertyWideAlignment = .stretch
        KeyboardSettings.wideAlignment = .leading
        XCTAssertEqual(KeyboardSettings.qwertyWideAlignment, .stretch)
    }

    func testAlignmentDependsOnLayout() {
        KeyboardSettings.wideAlignment = .trailing
        KeyboardSettings.qwertyWideAlignment = .stretch
        state.reloadSettings()
        XCTAssertEqual(state.layout, .flick)
        XCTAssertEqual(state.wideAlignment, .trailing)
        state.toggleLayout()
        XCTAssertEqual(state.wideAlignment, .stretch)
        state.toggleLayout()
        XCTAssertEqual(state.wideAlignment, .trailing)
    }

    private func placement(
        _ width: CGFloat, wide: KeyboardSettings.WideAlignment = .center, wideWidth: CGFloat = 440, sideGap: CGFloat = 150,
        outer: KeyboardSettings.WideAlignment = .stretch, outerWidth: CGFloat = 400
    ) -> KeyboardView.Placement {
        KeyboardView.placement(
            in: width, wide: wide, wideWidth: wideWidth, sideGap: sideGap, outer: outer, outerWidth: outerWidth
        )
    }

    func testPlacementOnTheOuterScreen() {
        XCTAssertEqual(placement(466), .init(width: 466), "初期値は全幅")
        XCTAssertEqual(placement(466, outer: .leading), .init(width: 400, alignment: .leading))
        XCTAssertEqual(placement(466, outer: .center), .init(width: 400))
        XCTAssertEqual(placement(466, outer: .trailing, outerWidth: 340), .init(width: 340, alignment: .trailing))
        // The setting for wide screens does not apply here
        XCTAssertEqual(placement(466, wide: .both), .init(width: 466))
        XCTAssertEqual(placement(600, wide: .trailing, outer: .leading), .init(width: 400, alignment: .leading))
    }

    func testPlacementOnOtherScreensIgnoresTheOuterSetting() {
        for width: CGFloat in [375, 402, 440] {
            XCTAssertEqual(placement(width, wide: .trailing, outer: .trailing, outerWidth: 340), .init(width: width))
        }
        XCTAssertEqual(placement(790, wide: .trailing, outer: .leading), .init(width: 440, alignment: .trailing))
        XCTAssertEqual(placement(790, wide: .stretch, outer: .leading), .init(width: 790))
        XCTAssertEqual(placement(790, wide: .both, outer: .leading), .init(width: 790, sideWidth: 320))
        XCTAssertEqual(placement(601, outer: .leading), .init(width: 440))
    }

    func testPlacementOnWideScreensUsesTheChosenWidthAndGap() {
        XCTAssertEqual(placement(790, wide: .leading, wideWidth: 340), .init(width: 340, alignment: .leading))
        XCTAssertEqual(placement(790, wide: .trailing, wideWidth: 700), .init(width: 700, alignment: .trailing))
        // Not wider than the screen
        XCTAssertEqual(placement(620, wide: .center, wideWidth: 700), .init(width: 620))
        XCTAssertEqual(placement(790, wide: .both, wideWidth: 340, sideGap: 250), .init(width: 790, sideWidth: 270))
        XCTAssertEqual(placement(790, wide: .stretch, wideWidth: 340, sideGap: 250), .init(width: 790))
    }

    func testReloadSettingsPicksUpWideWidthAndGap() {
        XCTAssertEqual(state.wideWidth, 440)
        XCTAssertEqual(state.sideGap, 150)
        KeyboardSettings.wideWidth = 520
        KeyboardSettings.sideGap = 80
        state.reloadSettings()
        XCTAssertEqual(state.wideWidth, 520)
        XCTAssertEqual(state.sideGap, 80)
        // QWERTY follows the flick keyboard until chosen on its own
        state.toggleLayout()
        XCTAssertEqual(state.wideWidth, 520)
        XCTAssertEqual(state.sideGap, 80)
        KeyboardSettings.qwertyWideWidth = 640
        KeyboardSettings.qwertySideGap = 200
        state.reloadSettings()
        XCTAssertEqual(state.wideWidth, 640)
        XCTAssertEqual(state.sideGap, 200)
        state.toggleLayout()
        XCTAssertEqual(state.wideWidth, 520)
        XCTAssertEqual(state.sideGap, 80)
    }

    func testReloadSettingsPicksUpOuterScreen() {
        XCTAssertEqual(state.outerAlignment, .stretch)
        XCTAssertEqual(state.outerWidth, 400)
        KeyboardSettings.outerAlignment = .trailing
        KeyboardSettings.outerWidth = 360
        state.reloadSettings()
        XCTAssertEqual(state.outerAlignment, .trailing)
        XCTAssertEqual(state.outerWidth, 360)
        // QWERTY follows the flick keyboard until chosen on its own
        state.toggleLayout()
        XCTAssertEqual(state.outerAlignment, .trailing)
        XCTAssertEqual(state.outerWidth, 360)
        KeyboardSettings.qwertyOuterAlignment = .center
        KeyboardSettings.qwertyOuterWidth = 430
        state.reloadSettings()
        XCTAssertEqual(state.outerAlignment, .center)
        XCTAssertEqual(state.outerWidth, 430)
        state.toggleLayout()
        XCTAssertEqual(state.outerAlignment, .trailing)
        XCTAssertEqual(state.outerWidth, 360)
    }

    func testSwitchForLearningIsTheFirstRow() {
        let snippets = (0..<10).map { Snippet(text: "\($0)") }
        XCTAssertEqual(SnippetMenuItem.items(from: snippets).count, SnippetMenuLayout.maxRows)
        let items = SnippetMenuItem.items(from: snippets, isLearningPaused: true)
        XCTAssertEqual(items.first, .learning(isPaused: true))
        XCTAssertEqual(items.count, SnippetMenuLayout.maxRows)
        XCTAssertEqual(SnippetMenuItem.items(from: [], isLearningPaused: false), [.learning(isPaused: false)])
    }

    func testInsertSnippetCommitsComposingTextFirst() {
        type("あ")
        state.insertSnippet(Snippet(text: "定型\n文"))
        XCTAssertEqual(proxy.committed, "あ定型\n文")
        XCTAssertFalse(state.isComposing)
    }

    /// The app's snippet screen (snippetMenuRows in SnippetListView) explains that the list shows 6 items
    func testSnippetMenuShowsSixRows() {
        XCTAssertEqual(SnippetMenuLayout.maxRows, 6)
    }

    func testSnippetMenuLoadsSavedSnippetsUpToMaxRows() {
        SnippetStore.save((1...8).map { Snippet(text: "定型文\($0)") })
        let menu = SnippetMenuModel()
        menu.show(key: CGRect(x: 6, y: 210, width: 48, height: 48), minX: 0, maxX: 400)
        XCTAssertTrue(menu.isVisible)
        XCTAssertEqual(menu.items, SnippetStore.load().prefix(6).map { .snippet($0) })
        menu.hide()
        XCTAssertFalse(menu.isVisible)
        XCTAssertEqual(menu.hover, SnippetMenuHover())
    }

    func testSnippetMenuPutsCategoriesAboveOtherSnippets() {
        let snippets = [Snippet(text: "a")] + (1...7).map { Snippet(text: "仕事\($0)", category: "仕事") }
            + (1...5).map { Snippet(text: "他\($0)") } + [Snippet(text: "b", category: "家")]
        let items = SnippetMenuItem.items(from: snippets)
        XCTAssertEqual(items, [
            .category("仕事", Array(snippets[1...6])), .category("家", [snippets[13]]),
            .snippet(snippets[0]), .snippet(snippets[8]), .snippet(snippets[9]), .snippet(snippets[10]),
        ])
    }

    /// The menu of a globe key in the bottom left corner: 仕事 (3 snippets), 家 (1), then あ and い in no category
    private func categoryMenu(key: CGRect = CGRect(x: 6, y: KeyboardView.totalHeight - 54, width: 48, height: 48)) -> SnippetMenuModel {
        SnippetStore.save([
            Snippet(text: "仕事1", category: "仕事"), Snippet(text: "仕事2", category: "仕事"), Snippet(text: "仕事3", category: "仕事"),
            Snippet(text: "家1", category: "家"), Snippet(text: "あ"), Snippet(text: "い"),
        ])
        let menu = SnippetMenuModel()
        menu.show(key: key, minX: 0, maxX: 400)
        return menu
    }

    /// Move over points: the distance from the key's side of the list, and the row (of 4) in the first list
    private func slide(_ menu: SnippetMenuModel, _ points: (CGFloat, CGFloat)...) {
        let frame = SnippetMenuLayout.frame(area: menu.area, rows: 4)
        for (distance, row) in points {
            menu.hover(at: CGPoint(
                x: menu.area.isLeftOfKey ? frame.maxX - distance : frame.minX + distance,
                y: frame.minY + (row + 0.5) * SnippetMenuLayout.rowHeight
            ))
        }
    }

    func testSlidingIntoACategorySelectsItsSnippets() {
        // The same to the right of a key on the left, and to the left of a key on the right
        for x: CGFloat in [6, 346] {
            let menu = categoryMenu(key: CGRect(x: x, y: KeyboardView.totalHeight - 54, width: 48, height: 48))
            XCTAssertEqual(menu.area.isLeftOfKey, x > 200)
            slide(menu, (20, 3))
            XCTAssertEqual(menu.selection?.text, "い")
            XCTAssertNil(menu.openCategory)
            // On the category's row it opens, but lifting there enters nothing
            slide(menu, (20, 0))
            XCTAssertEqual(menu.openCategory?.snippets.map(\.text), ["仕事1", "仕事2", "仕事3"])
            XCTAssertNil(menu.selection)
            slide(menu, (200, 0))
            XCTAssertEqual(menu.selection?.text, "仕事1")
            slide(menu, (200, 2))
            XCTAssertEqual(menu.selection?.text, "仕事3")
            // Back to the key's side: the row under the finger again
            slide(menu, (60, 2))
            XCTAssertEqual(menu.selection?.text, "あ")
            slide(menu, (-10, 2))
            XCTAssertNil(menu.selection)
            XCTAssertNil(menu.openCategory)
        }
    }

    /// A diagonal way from a category to its lower snippets crosses other rows without closing it
    func testDiagonalWayIntoACategoryKeepsItOpen() {
        let menu = categoryMenu()
        slide(menu, (20, 0), (80, 1), (110, 1.4))
        XCTAssertEqual(menu.hover, SnippetMenuHover(row: 0))
        slide(menu, (160, 2))
        XCTAssertEqual(menu.selection?.text, "仕事3")
        // Straight down goes to the next rows
        let other = categoryMenu()
        slide(other, (20, 0), (22, 1))
        XCTAssertEqual(other.openCategory?.snippets.map(\.text), ["家1"])
        slide(other, (22, 2))
        XCTAssertEqual(other.selection?.text, "あ")
    }

    /// Going up on the far side passes the categories; a category is entered only by moving on away from the key
    func testGoingUpOnTheFarSideDoesNotEnterACategory() {
        let menu = categoryMenu()
        slide(menu, (200, 3), (200, 2), (200, 1))
        XCTAssertEqual(menu.hover, SnippetMenuHover(row: 1))
        slide(menu, (205, 0))
        XCTAssertEqual(menu.hover, SnippetMenuHover(row: 0))
        XCTAssertNil(menu.selection)
        slide(menu, (235, 0))
        XCTAssertEqual(menu.selection?.text, "仕事1")
        // A quick slide straight from the key counts from the key
        let quick = categoryMenu()
        slide(quick, (200, 1))
        XCTAssertEqual(quick.selection?.text, "家1")
    }

    /// An open category starts at its row, and moves up when it does not fit below
    func testCategoryContentsStayInTheKeyboard() {
        let menu = categoryMenu()
        let list = SnippetMenuLayout.frame(area: menu.area, rows: 4)
        func contents(rows: Int, row: Int) -> CGRect {
            SnippetMenuLayout.contentFrame(
                area: menu.area, rows: rows, categoryRow: row, listRows: 4, keyboardHeight: KeyboardView.totalHeight
            )
        }
        XCTAssertEqual(contents(rows: 2, row: 1).minY, list.minY + SnippetMenuLayout.rowHeight)
        XCTAssertEqual(contents(rows: 2, row: 1).maxX, list.maxX)
        XCTAssertEqual(contents(rows: 2, row: 1).minX, list.minX + SnippetMenuLayout.categoryWidth(area: menu.area))
        let tall = contents(rows: SnippetMenuLayout.maxRows, row: 3)
        XCTAssertGreaterThanOrEqual(tall.minY, KeyboardView.padding)
        XCTAssertLessThanOrEqual(tall.maxY, KeyboardView.totalHeight - KeyboardView.padding)
    }

    func testSnippetMenuRowUnderFinger() {
        let rows = 3
        // The globe key in the bottom left corner
        let area = SnippetMenuLayout.area(
            key: CGRect(x: 6, y: KeyboardView.totalHeight - 54, width: 48, height: 48), minX: 0, maxX: 400,
            keyboardHeight: KeyboardView.totalHeight
        )
        let frame = SnippetMenuLayout.frame(area: area, rows: rows)
        XCTAssertEqual(frame.minX, 60)
        XCTAssertEqual(frame.maxX, 400 - KeyboardView.padding)
        XCTAssertEqual(frame.maxY, KeyboardView.totalHeight - KeyboardView.padding)
        func index(_ x: CGFloat, _ y: CGFloat) -> Int? {
            SnippetMenuLayout.index(at: CGPoint(x: x, y: y), area: area, rows: rows)
        }
        // Over the globe key (left of the list) nothing is selected yet
        XCTAssertNil(index(50, frame.maxY - 5))
        XCTAssertEqual(index(100, frame.minY + 5), 0)
        XCTAssertEqual(index(100, frame.minY + SnippetMenuLayout.rowHeight + 5), 1)
        XCTAssertEqual(index(100, frame.maxY - 5), 2)
        // Even when the finger goes above or below the list, the edge row stays selected
        XCTAssertEqual(index(100, 0), 0)
        XCTAssertEqual(index(100, frame.maxY + 50), 2)
        XCTAssertNil(SnippetMenuLayout.index(at: CGPoint(x: 100, y: 100), area: area, rows: 0))
    }

    /// The globe key moved to the top right in the settings: the list opens to its left, and stays within the keyboard
    func testSnippetMenuOpensLeftOfAKeyOnTheRight() {
        let key = CGRect(x: 346, y: 40, width: 48, height: 48)
        let area = SnippetMenuLayout.area(key: key, minX: 0, maxX: 400, keyboardHeight: KeyboardView.totalHeight)
        let frame = SnippetMenuLayout.frame(area: area, rows: 6)
        XCTAssertEqual(frame.minX, KeyboardView.padding)
        XCTAssertEqual(frame.maxX, 340)
        XCTAssertEqual(frame.minY, KeyboardView.padding)
        XCTAssertLessThanOrEqual(frame.maxY, KeyboardView.totalHeight - KeyboardView.padding)
        // Over the globe key nothing is selected; to its left, the row at the finger's height
        XCTAssertNil(SnippetMenuLayout.index(at: CGPoint(x: 370, y: 64), area: area, rows: 6))
        XCTAssertEqual(SnippetMenuLayout.index(at: CGPoint(x: 200, y: 64), area: area, rows: 6), 1)
        // A short list is next to the key
        XCTAssertEqual(SnippetMenuLayout.frame(area: area, rows: 1).maxY, key.maxY + KeyboardView.spacing)
    }

    func testSnippetStoreRoundTrip() {
        let snippets = [Snippet(text: "a"), Snippet(text: "改行\nあり")]
        SnippetStore.save(snippets)
        XCTAssertEqual(SnippetStore.load(), snippets)
    }
}

/// The row of digits above the QWERTY letters (off unless turned on). The keyboard grows by one row in QWERTY only
@MainActor
final class QwertyNumberRowTests: KeyboardStateTestCase {
    override func tearDown() async throws {
        KeyboardSettings.qwertyNumberRowWideOnly = false
        KeyboardSettings.keyHeightPercent = KeyboardSettings.defaultKeyHeightPercent
        KeyboardSettings.qwertyNumberRow = false
        try await super.tearDown()
    }

    func testOffByDefault() {
        XCTAssertFalse(state.qwertyNumberRow)
        state.toggleLayout()
        XCTAssertFalse(state.showsNumberRow)
        XCTAssertEqual(state.keyboardHeight, KeyboardView.totalHeight)
    }

    func testHeightFollowsTheLayout() {
        var heights: [CGFloat] = []
        state.onHeightChange = { heights.append($0) }
        KeyboardSettings.qwertyNumberRow = true
        state.reloadSettings()
        // Flick keeps its height
        XCTAssertFalse(state.showsNumberRow)
        XCTAssertEqual(heights, [])

        state.toggleLayout()
        XCTAssertTrue(state.showsNumberRow)
        let tall = KeyboardView.totalHeight + KeyboardView.numberRowHeight
        XCTAssertEqual(state.keyboardHeight, tall)
        XCTAssertEqual(state.snippetMenu.keyboardHeight, tall)

        // "123" keeps the height
        state.switchTab()
        XCTAssertEqual(state.tab, .number)
        XCTAssertEqual(state.keyboardHeight, tall)

        state.toggleLayout()
        XCTAssertEqual(heights, [tall, KeyboardView.totalHeight])
    }

    /// Follows when the device is opened or closed, and not on a phone held sideways, which is wide too
    func testOnlyOnWideScreensWhenChosen() {
        KeyboardSettings.qwertyNumberRow = true
        KeyboardSettings.qwertyNumberRowWideOnly = true
        state.reloadSettings()
        state.toggleLayout()
        XCTAssertFalse(state.showsNumberRow)
        var heights: [CGFloat] = []
        state.onHeightChange = { heights.append($0) }
        state.setRoom(width: 790, isShort: false)
        XCTAssertTrue(state.showsNumberRow)
        state.setRoom(width: 466, isShort: false)
        XCTAssertFalse(state.showsNumberRow)
        state.setRoom(width: 790, isShort: true)
        XCTAssertFalse(state.showsNumberRow)
        XCTAssertEqual(heights, [KeyboardView.totalHeight + KeyboardView.numberRowHeight, KeyboardView.totalHeight])
    }

    /// Only the rows of keys grow. Held sideways they do not get taller than standard
    func testKeyHeight() {
        KeyboardSettings.keyHeightPercent = 120
        state.reloadSettings()
        let keys = KeyboardView.totalHeight - KeyboardView.candidateBarHeight
        XCTAssertEqual(state.keyboardHeight, KeyboardView.candidateBarHeight + (keys * 1.2).rounded())
        state.setRoom(width: 850, isShort: true)
        XCTAssertEqual(state.keyboardHeight, KeyboardView.totalHeight)
        KeyboardSettings.keyHeightPercent = 90
        state.reloadSettings()
        XCTAssertEqual(state.keyboardHeight, KeyboardView.candidateBarHeight + (keys * 0.9).rounded())
        // The list of snippets still fits
        XCTAssertGreaterThanOrEqual(
            state.keyboardHeight - KeyboardView.padding * 2, CGFloat(SnippetMenuLayout.maxRows) * SnippetMenuLayout.rowHeight
        )
    }

    func testAddsUpWithTheSyntaxRow() {
        KeyboardSettings.qwertyNumberRow = true
        state.reloadSettings()
        state.toggleLayout()
        state.prepareSyntax(for: "markdown")
        XCTAssertEqual(
            state.keyboardHeight,
            KeyboardView.totalHeight + KeyboardView.numberRowHeight + KeyboardView.syntaxRowHeight
        )
    }

    func testTurningOffInQwertyShrinks() {
        KeyboardSettings.qwertyNumberRow = true
        state.reloadSettings()
        state.toggleLayout()
        var heights: [CGFloat] = []
        state.onHeightChange = { heights.append($0) }
        KeyboardSettings.qwertyNumberRow = false
        state.reloadSettings()
        XCTAssertEqual(heights, [KeyboardView.totalHeight])
    }
}

/// Digits by flicking down the QWERTY top row (off unless turned on)
@MainActor
final class QwertyFlickDigitsSettingTests: KeyboardStateTestCase {
    override func tearDown() async throws {
        KeyboardSettings.qwertyFlickDigits = false
        try await super.tearDown()
    }

    func testOffByDefaultAndReloaded() {
        XCTAssertFalse(state.qwertyFlickDigits)
        KeyboardSettings.qwertyFlickDigits = true
        state.reloadSettings()
        XCTAssertTrue(state.qwertyFlickDigits)
    }

    func testDigitsMatchTheTopRow() {
        let digits = "qwertyuiop".map { FlickSymbols.qwertyOriginal(key: String($0), digits: true, uppercase: false)[4] }
        XCTAssertEqual(digits, ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"])
    }
}

/// Uppercase by flicking QWERTY letters up (off unless turned on)
@MainActor
final class QwertyFlickUppercaseTests: KeyboardStateTestCase {
    override func tearDown() async throws {
        KeyboardSettings.qwertyFlickUppercase = false
        try await super.tearDown()
    }

    func testOffByDefaultAndReloaded() {
        XCTAssertFalse(state.qwertyFlickUppercase)
        KeyboardSettings.qwertyFlickUppercase = true
        state.reloadSettings()
        XCTAssertTrue(state.qwertyFlickUppercase)
    }

    private func labels(_ key: String, _ changes: [String: String] = [:], digits: Bool = false, uppercase: Bool = false, isShifted: Bool = false) -> [String] {
        QwertyKeys.letterLabels(
            key: key, symbols: FlickSymbols(changes: changes), digits: digits, uppercase: uppercase, isShifted: isShifted
        )
    }

    func testLetterLabels() {
        // Nothing turned on: a plain letter key
        XCTAssertEqual(labels("a"), ["a", "", "", "", ""])
        XCTAssertEqual(labels("a", uppercase: true), ["a", "", "A", "", ""])
        XCTAssertEqual(labels("q", digits: true, uppercase: true), ["q", "", "Q", "", "1"])
        XCTAssertEqual(labels("p", digits: true), ["p", "", "", "", "0"])
        // Not a letter: no uppercase
        XCTAssertEqual(labels(",", digits: true, uppercase: true), [",", "", "", "", ""])
        // Symbols chosen in the settings; the letters among them follow the shift
        XCTAssertEqual(labels("q", ["qwerty/q/1": "@", "qwerty/q/4": "é"], digits: true, isShifted: true), ["Q", "@", "", "", "É"])
        // The tap of "." and "," can be changed, not that of a letter
        XCTAssertEqual(labels(".", ["qwerty/./0": "…"]), ["…", ",", ":", "", ";"])
        XCTAssertEqual(labels(",", ["qwerty/,/0": "、", "qwerty/,/2": "。"]), ["、", "", "。", "", ""])
        XCTAssertEqual(labels("q", ["qwerty/q/0": "@"]), ["q", "", "", "", ""])
        XCTAssertEqual(QwertyKeys.typedText("…", key: "."), "…")
        XCTAssertEqual(QwertyKeys.typedText("Q", key: "q"), "q", "大文字にするのはinputQwerty")
    }

    func testLetterHint() {
        let changed = labels("q", ["qwerty/q/1": "@"], digits: true, uppercase: true)
        XCTAssertEqual(QwertyKeys.letterHint(changed, showsSymbols: false, digits: true), "1", "オフでも数字は今までどおり出す")
        XCTAssertEqual(QwertyKeys.letterHint(changed, showsSymbols: true, digits: true), "@1")
        XCTAssertNil(QwertyKeys.letterHint(labels("q", ["qwerty/q/4": "!"], digits: true), showsSymbols: false, digits: true))
        XCTAssertNil(QwertyKeys.letterHint(labels("."), showsSymbols: false, digits: true))
        XCTAssertEqual(QwertyKeys.letterHint(labels("."), showsSymbols: true, digits: true), ",:;")
    }

    func testUppercaseLetterUsesUpAOneLetterShift() {
        state.toggleLayout()
        state.inputQwerty("H")
        state.inputQwerty("i")
        XCTAssertEqual(proxy.before, "Hi")
        // A shift for one letter is used up by the uppercase letter, so the next one is lowercase again
        state.toggleShift()
        state.inputQwerty("A")
        state.inputQwerty("b")
        XCTAssertEqual(proxy.before, "HiAb")
        XCTAssertEqual(state.shift, .off)
    }
}

/// After "→" on the numbers page, the bar offers the arrows of the other directions
final class SymbolVariantTests: KeyboardStateTestCase {
    func testArrowOffersOtherDirections() {
        proxy.reset(before: "a")
        state.inputDirect("→")
        XCTAssertEqual(Array(state.barItems.prefix(3)), ["←", "↑", "↓"])
        XCTAssertFalse(state.barItems.contains("→"))
    }

    /// Choosing settles the arrow: the bar closes instead of offering more
    func testTappingVariantReplacesTheArrowAndClosesTheBar() {
        proxy.reset(before: "a")
        state.inputDirect("→")
        state.tapBarItem(state.barItems.firstIndex(of: "↑")!)
        XCTAssertEqual(proxy.before, "a↑")
        XCTAssertTrue(state.barItems.isEmpty)
    }

    func testTypingOnClearsTheVariants() {
        state.inputDirect("→")
        state.inputDirect("1")
        XCTAssertTrue(state.barItems.isEmpty)
        XCTAssertEqual(proxy.before, "→1")
    }

    func testDeletingTheArrowClearsTheVariants() {
        state.inputDirect("→")
        state.delete()
        XCTAssertTrue(state.barItems.isEmpty)
    }

    /// The cursor was moved by tapping in the text field: the variant must not delete the text there
    func testTappingVariantAfterTheCursorMovedChangesNothing() {
        state.inputDirect("→")
        proxy.reset(before: "abc")
        state.tapBarItem(0)
        XCTAssertEqual(proxy.before, "abc")
        XCTAssertTrue(state.barItems.isEmpty)
    }

    func testOtherSymbolsOfferNothing() {
        state.inputDirect("☆")
        XCTAssertTrue(state.barItems.isEmpty)
    }
}
