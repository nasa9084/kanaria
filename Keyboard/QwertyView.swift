import SwiftUI

/// QWERTY layout keys. Switch between letters (English, or romaji on the board for that) and numbers/symbols
struct QwertyKeys: View {
    @ObservedObject var state: KeyboardState
    /// Width of the area where keys are laid out
    let width: CGFloat
    /// The whole keyboard, or its left or right half (on a wide screen with the keys on both sides)
    var side = KeyboardView.Side.whole
    /// The left and right limits of the snippet list (whole-keyboard coordinates)
    let menuMinX: CGFloat
    let menuMaxX: CGFloat

    @Environment(\.keyMetrics) private var metrics
    @Environment(\.keyFont) private var keyFont
    private var spacing: CGFloat { metrics.spacing }
    /// On a wide screen with the keyboard stretched, lay the keys out like a full-size keyboard
    /// (delete at the right of the top row, return at the right of the second row, shift on both sides)
    private var isWide: Bool { side == .whole && width > KeyboardView.wideThreshold }
    /// Width of one character key. 10 per row, or on a wide screen 10 keys plus a delete key 1.5 keys wide.
    /// Half of the keyboard has 5 keys per row, plus the delete key on the right half
    private var unit: CGFloat {
        if side != .whole { return (width - spacing * 5) / 6.5 }
        return isWide ? (width - spacing * 10) / 11.5 : (width - spacing * 9) / 10
    }
    /// Width of the function keys in the bottom row (switch, globe, return)
    private var bottomSideWidth: CGFloat { unit * 1.25 }

    private static let letters = [
        ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l", "."],
        ["z", "x", "c", "v", "b", "n", "m"],
    ]
    /// Letters on a wide screen. The "." moves to the third row, next to ","
    private static let wideLetters = [
        ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
        ["z", "x", "c", "v", "b", "n", "m", ",", "."],
    ]

    /// For Japanese, with "ー" and the punctuation in the places of "." and ","
    private static let kanaLetters: [[String]] = [letters[0], letters[1].dropLast() + ["ー"], letters[2] + ["、"]]
    private static let wideKanaLetters: [[String]] = [wideLetters[0], wideLetters[1] + ["ー"], wideLetters[2].dropLast(2) + ["、", "。"]]

    /// The digits of the number row
    private static let numberRowDigits = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]

    private var letterRows: [[String]] {
        let hasWideRows = isWide || side != .whole
        if state.tab == .kana { return hasWideRows ? Self.wideKanaLetters : Self.kanaLetters }
        return hasWideRows ? Self.wideLetters : Self.letters
    }

    /// Whether to show the number row above the letters (turned on in the settings).
    /// The numbers/symbols page already has digits in its top row, so there the row is left out and the four rows grow to fill its space
    private var showsNumberRow: Bool { state.showsNumberRow && state.tab != .number }

    /// The labels of a letter key, [center, left, up, right, down]: what is turned on in the settings (the uppercase letter,
    /// the digit) and the symbols chosen there. While shifted, letters are uppercase
    static func letterLabels(key: String, symbols: FlickSymbols, digits: Bool, uppercase: Bool, isShifted: Bool) -> [String] {
        let labels = symbols.labels(FlickSymbols.qwertyOriginal(key: key, digits: digits, uppercase: uppercase), page: .qwerty)
        return isShifted ? labels.map { $0.uppercased() } : labels
    }

    /// What a tap hands to inputQwerty: a letter without the shift (applied there), or the symbol on "." and ","
    static func typedText(_ center: String, key: String) -> String {
        key.first?.isLetter == true ? key : center
    }

    /// The small characters in the corner of a letter key: all the symbols of its flicks when turned on in the settings,
    /// otherwise only the digit of the top row
    static func letterHint(_ labels: [String], showsSymbols: Bool, digits: Bool) -> String? {
        if showsSymbols {
            return FlickSymbols.hint(labels)
        }
        let original = FlickSymbols.qwertyOriginal(key: labels[0].lowercased(), digits: digits, uppercase: false)[4]
        return labels[0] != "." && !original.isEmpty && labels[4] == original ? original : nil
    }

    var body: some View {
        if side == .left {
            leftHalf
        } else if side == .right {
            rightHalf
        } else if isWide {
            wideBody
        } else {
            VStack(spacing: spacing) {
                if showsNumberRow {
                    numberRow
                }
                characterRow(0)
                characterRow(1)
                HStack(spacing: spacing) {
                    modeKey
                    characterRow(2)
                    emojiKey
                    deleteKey
                }
                bottomRow(state.functionKeyLayout[.qwerty])
            }
        }
    }

    /// Layout for a wide screen. Delete, return and shift take the places they have on a full-size keyboard
    private var wideBody: some View {
        VStack(spacing: spacing) {
            if showsNumberRow {
                HStack(spacing: spacing) {
                    numberRow
                    // Keep the digits over the letters: leave the space of the delete key below empty
                    Color.clear
                }
            }
            HStack(spacing: spacing) {
                characterRow(0)
                deleteKey
            }
            HStack(spacing: spacing) {
                // Letters are shifted half a key to the right, as on a full-size keyboard
                characterRow(1)
                    .padding(.leading, state.tab == .number ? 0 : unit / 2)
                returnKey
            }
            HStack(spacing: spacing) {
                modeKey
                characterRow(2)
                emojiKey
                rightModeKey
            }
            bottomRow(state.functionKeyLayout.wideBottomRow)
        }
    }

    // MARK: - Halves (the wide layout split in the middle, one half for each thumb)

    /// The keys of a row on this side (all of them when the keyboard is in one piece).
    /// The left half has 5 of each row, or 4 of the third row of the numbers/symbols page, which has fewer keys
    private func onThisSide<Key>(_ keys: [Key], row: Int) -> [Key] {
        let leftCount = row == 2 && state.tab == .number ? 4 : 5
        return switch side {
        case .whole: keys
        case .left: Array(keys.prefix(leftCount))
        case .right: Array(keys.dropFirst(leftCount))
        }
    }

    /// The shift to the right of the second row, as on a full-size keyboard
    private var secondRowIndent: CGFloat { state.tab == .number ? 0 : unit / 2 }

    /// The keys keep to the left edge; the ends of the rows toward the middle are uneven
    private var leftHalf: some View {
        VStack(alignment: .leading, spacing: spacing) {
            if showsNumberRow {
                digitRow(Self.numberRowDigits.prefix(5))
            }
            characterRow(0)
            characterRow(1)
                .padding(.leading, secondRowIndent)
            HStack(spacing: spacing) {
                modeKey.frame(width: bottomSideWidth)
                characterRow(2)
            }
            bottomRow(state.functionKeyLayout.halvedBottomRow.left)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var rightHalf: some View {
        VStack(alignment: .trailing, spacing: spacing) {
            if showsNumberRow {
                // Keep the digits over the letters: leave the space of the delete key below empty
                digitRow(Self.numberRowDigits.suffix(5))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: spacing) {
                characterRow(0)
                deleteKey
            }
            HStack(spacing: spacing) {
                characterRow(1)
                returnKey
            }
            .padding(.leading, secondRowIndent)
            HStack(spacing: spacing) {
                characterRow(2)
                emojiKey
                rightModeKey.frame(width: bottomSideWidth)
            }
            bottomRow(state.functionKeyLayout.halvedBottomRow.right)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    // MARK: - Function keys

    /// The bottom row, in the order arranged in the settings. The space key takes the width the others leave
    private func bottomRow(_ keys: [FunctionKeyLayout.Key]) -> some View {
        HStack(spacing: spacing) {
            ForEach(FunctionKeyLayout.groupingArrows(keys), id: \.self) { group in
                if group.count > 1 {
                    // Close up the gap between the two arrows so they look like one unit
                    HStack(spacing: metrics.arrowSpacing) {
                        ForEach(group, id: \.self) { bottomKey($0) }
                    }
                    .frame(width: unit * 1.9)
                } else {
                    bottomKey(group[0])
                        .frame(width: group[0].isArrow ? unit * 0.95 : nil)
                }
            }
        }
    }

    @ViewBuilder private func bottomKey(_ key: FunctionKeyLayout.Key) -> some View {
        switch key {
        case .switchTab: switchKey
        case .globe: globeKey
        case .dismiss: dismissKey
        case .space: spaceKey
        case .cursorLeft: FunctionKey(label: .symbol("arrow.left"), id: "cursor-left") { state.moveCursor(-1) }
        case .cursorRight: FunctionKey(label: .symbol("arrow.right"), id: "cursor-right") { state.moveCursor(1) }
        case .enter: returnKey.frame(width: bottomSideWidth)
        case .learning: LearningKey(state: state).frame(width: unit)
        // Not in the bottom row (it is at the end of an upper row)
        case .delete: EmptyView()
        }
    }

    @ViewBuilder private var emojiKey: some View {
        if state.tab == .number, state.symbolPage == 0 {
            PressKey(
                color: metrics.normalColor, pressedColor: metrics.pressedColor,
                identifier: "emoji-open", accessibilityLabel: "絵文字",
                action: { state.openEmoji() }
            ) {
                Image(systemName: "face.smiling").font(.system(size: 20))
            }
            .frame(width: unit)
        }
    }

    private var deleteKey: some View {
        DeleteKey(
            flick: state.flick,
            onDelete: { state.delete() },
            onDeleteToLineStart: { state.deleteToLineStart() },
            onDeleteToLineEnd: { state.deleteToLineEnd() }
        )
    }

    private var switchKey: some View {
        FunctionKey(label: .text(state.nextTab == .number ? "123" : state.nextTab.title)) { state.switchTab() }
            .frame(width: bottomSideWidth)
    }

    private var globeKey: some View {
        GlobeKey(
            menu: state.snippetMenu,
            menuMinX: menuMinX,
            menuMaxX: menuMaxX,
            onTap: { state.toggleLayout() },
            onMenuOpen: { state.playSound(.function) },
            onSelect: { state.insertSnippet($0) }
        )
        .frame(width: bottomSideWidth)
    }

    private var dismissKey: some View {
        FunctionKey(label: .symbol("keyboard.chevron.compact.down"), id: "dismiss") { state.dismissKeyboard() }
            .frame(width: isWide || side != .whole ? bottomSideWidth : unit)
    }

    private var spaceKey: some View {
        // Also tells the QWERTY for Japanese from the one for English
        let title = state.isComposing ? "変換" : state.board == .romaji ? "空白" : "space"
        return PressKey(
            color: metrics.normalColor, pressedColor: metrics.pressedColor,
            identifier: "space", accessibilityLabel: title,
            swipe: state.spaceSwipe,
            action: { state.space() }
        ) {
            Text(title).font(keyFont, size: 16)
        }
    }

    private var returnKey: some View {
        FunctionKey(label: state.isComposing ? .text("確定") : .symbol("return"), isProminent: state.isComposing, id: "return") { state.enter() }
    }

    /// The character keys of a row: letters, or on the numbers/symbols page the symbols chosen in the settings
    @ViewBuilder private func characterRow(_ row: Int) -> some View {
        if state.tab == .number {
            symbolRow(onThisSide(SymbolLayout.positions(page: state.symbolPage)[row], row: row))
        } else {
            letterRow(onThisSide(letterRows[row], row: row))
        }
    }

    /// Keys are identified by their place, because the same symbol can be on more than one key
    private func symbolRow(_ positions: [SymbolLayout.Position]) -> some View {
        HStack(spacing: spacing) {
            ForEach(positions, id: \.self) { position in
                let key = state.symbolLayout[position]
                if key.flicks.isEmpty {
                    LetterKey(label: key.center, flick: state.flick) { state.inputQwerty(key.center) }
                        .frame(width: unit)
                } else {
                    FlickKey(
                        labels: key.labels,
                        cornerHint: key.flicks.joined(),
                        identifier: "key-\(key.center)",
                        page: .qwerty,
                        flick: state.flick
                    ) { state.inputQwerty($0) }
                    .frame(width: unit)
                }
            }
        }
    }

    private func letterRow(_ keys: [String]) -> some View {
        HStack(spacing: spacing) {
            ForEach(keys, id: \.self) { key in
                let labels = Self.letterLabels(
                    key: key, symbols: state.flickSymbols, digits: state.qwertyFlickDigits,
                    uppercase: state.qwertyFlickUppercase, isShifted: state.shift != .off
                )
                if key == "、" {
                    // The same key as on the flick keyboard
                    let punctuation = state.flickSymbols.labels(KanaTable.punctuation, page: .kana)
                    FlickKey(
                        labels: punctuation, title: FlickSymbols.punctuationTitle(punctuation), page: .kana,
                        originalCenter: key, flick: state.flick
                    ) { state.inputKana($0) }
                    .frame(width: unit)
                } else if key == "ー" || key == "。" {
                    LetterKey(label: key, flick: state.flick) { state.inputKana(key) }
                        .frame(width: unit)
                } else if labels.dropFirst().allSatisfy(\.isEmpty) {
                    LetterKey(label: labels[0], flick: state.flick) { state.inputQwerty(Self.typedText(labels[0], key: key)) }
                        .frame(width: unit)
                } else {
                    // Tap for the letter, flick for what is on that direction.
                    // A FlickKey keeps a fast flick on the key where it began (KeyTouch.swift), so flicking up from the
                    // second or third row does not turn into the key of the row above
                    FlickKey(
                        labels: labels,
                        cornerHint: Self.letterHint(labels, showsSymbols: state.flickSymbolHints, digits: state.qwertyFlickDigits),
                        // "." keeps the name of a flick key ("flick-."), as it always flicked
                        identifier: key == "." ? nil : "key-\(labels[0])",
                        page: .qwerty,
                        originalCenter: key,
                        flick: state.flick
                    ) { typed in
                        state.inputQwerty(typed == labels[0] ? Self.typedText(typed, key: key) : typed)
                    }
                    .frame(width: unit)
                }
            }
        }
    }

    /// The row of digits above the letters (tap only)
    private var numberRow: some View { digitRow(Self.numberRowDigits[...]) }

    private func digitRow(_ digits: ArraySlice<String>) -> some View {
        HStack(spacing: spacing) {
            ForEach(digits, id: \.self) { digit in
                LetterKey(label: digit, flick: state.flick) { state.inputQwerty(digit) }
                    .frame(width: unit)
            }
        }
    }

    /// Left end of the third row. Shift for letters, page switch of symbols for numbers/symbols
    @ViewBuilder private var modeKey: some View {
        if state.tab == .number {
            FunctionKey(label: .text(state.symbolPage == 0 ? "#+=" : "123")) { state.toggleSymbolPage() }
        } else {
            FunctionKey(label: .symbol(shiftSymbol), id: "shift") { state.toggleShift() }
        }
    }

    /// The same key at the right end of the third row (wide layouts)
    @ViewBuilder private var rightModeKey: some View {
        if state.tab == .number {
            modeKey
        } else {
            FunctionKey(label: .symbol(shiftSymbol), id: "shift-right") { state.toggleShift() }
        }
    }

    private var shiftSymbol: String {
        switch state.shift {
        case .off: "shift"
        case .once: "shift.fill"
        case .locked: "capslock.fill"
        }
    }
}

/// A key that enters one character on tap. While pressed, it extends upward to show the character large
struct LetterKey: View {
    let label: String
    let flick: FlickModel
    let action: () -> Void
    @Environment(\.keyMetrics) private var metrics
    @Environment(\.keyFont) private var keyFont

    /// Identifies this key to the flick display
    private final class Owner {}

    @State private var owner = Owner()

    var body: some View {
        GeometryReader { geometry in
            KeyFace(color: metrics.normalColor) {
                Text(label).font(keyFont, size: 22)
            }
            .foregroundStyle(metrics.textColor)
            .accessibilityHidden(true)
            // Touches are received with UIKit (KeyTouch.swift). To accessibility and tests, this looks like a single key
            .overlay {
                KeyTouchSurface(
                    identifier: "key-\(label)",
                    label: label,
                    kind: "文字キー",
                    began: { _ in
                        flick.update(FlickPreview(
                            frame: geometry.frame(in: .named(KeyboardView.coordinateSpace)),
                            direction: 2,
                            text: label
                        ), for: owner)
                    },
                    ended: { _, _ in
                        flick.update(nil, for: owner)
                        action()
                    },
                    cancelled: { flick.update(nil, for: owner) },
                    activate: action
                )
            }
        }
        .onDisappear { flick.update(nil, for: owner) }
    }
}
