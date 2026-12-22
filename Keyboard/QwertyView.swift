import SwiftUI

/// QWERTY layout keys. Switch between English and numbers/symbols (Japanese input is done with the flick layout)
struct QwertyKeys: View {
    @ObservedObject var state: KeyboardState
    /// Width of the area where keys are laid out
    let width: CGFloat
    /// The whole keyboard, or its left or right half (on a wide screen with the keys on both sides)
    var side = KeyboardView.Side.whole
    /// The left and right limits of the snippet list (whole-keyboard coordinates)
    let menuMinX: CGFloat
    let menuMaxX: CGFloat

    private var metrics: KeyMetrics { state.keyMetrics }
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

    /// Flick of the "." key. [center, left, up, right, down]
    private static let periodFlicks = [".", ",", ":", "", ";"]
    /// The digit entered by flicking down each key of the top letter row (when turned on in the settings)
    static let topRowDigits = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]

    private var letterRows: [[String]] { isWide || side != .whole ? Self.wideLetters : Self.letters }

    /// Whether to show the number row above the letters (turned on in the settings).
    /// The numbers/symbols page already has digits in its top row, so there the row is left out and the four rows grow to fill its space
    private var showsNumberRow: Bool { state.showsNumberRow && state.tab != .number }

    private var topRowDigits: [String]? {
        state.qwertyFlickDigits ? Self.topRowDigits : nil
    }

    /// Whether letter keys enter their uppercase letter when flicked up
    private var flicksUppercase: Bool { state.qwertyFlickUppercase }

    /// Flick labels of a letter key, [center, left, up, right, down]: the letter, the uppercase letter up
    /// (when turned on) and the digit down (top row, when turned on). nil when the key does not flick
    static func letterFlicks(label: String, key: String, digit: String?, uppercase: Bool) -> [String]? {
        let upper = uppercase && key.first?.isLetter == true ? key.uppercased() : ""
        let down = digit ?? ""
        guard !upper.isEmpty || !down.isEmpty else { return nil }
        return [label, "", upper, "", down]
    }

    /// The text a letter key enters, from the label FlickKey reports (the uppercase letter while shifted is the same either way)
    static func letterFlickText(typed: String, key: String, digit: String?) -> String {
        if let digit, typed == digit { return digit }
        return typed == key.uppercased() ? key.uppercased() : key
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
                digitRow(Self.topRowDigits.prefix(5))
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
                digitRow(Self.topRowDigits.suffix(5))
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
        FunctionKey(label: .text(state.tab == .number ? "ABC" : "123")) { state.switchTab() }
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
        PressKey(
            color: metrics.normalColor, pressedColor: metrics.pressedColor,
            identifier: nil, accessibilityLabel: "space",
            action: { state.space() }
        ) {
            Text("space").font(.system(size: 16))
        }
    }

    private var returnKey: some View {
        FunctionKey(label: .symbol("return"), id: "return") { state.enter() }
    }

    /// The character keys of a row: letters, or on the numbers/symbols page the symbols chosen in the settings
    @ViewBuilder private func characterRow(_ row: Int) -> some View {
        if state.tab == .number {
            symbolRow(onThisSide(SymbolLayout.positions(page: state.symbolPage)[row], row: row))
        } else {
            letterRow(
                onThisSide(letterRows[row], row: row),
                digits: row == 0 ? topRowDigits.map { onThisSide($0, row: row) } : nil
            )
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

    private func letterRow(_ keys: [String], digits: [String]? = nil) -> some View {
        HStack(spacing: spacing) {
            ForEach(Array(keys.enumerated()), id: \.element) { index, key in
                let label = state.shift == .off ? key : key.uppercased()
                let digit = digits.flatMap { $0.indices.contains(index) ? $0[index] : nil }
                if let labels = Self.letterFlicks(label: label, key: key, digit: digit, uppercase: flicksUppercase) {
                    // Tap for the letter, flick up for the uppercase letter, flick down for the digit (each when turned on).
                    // A FlickKey keeps a fast flick on the key where it began (KeyTouch.swift), so flicking up from the
                    // second or third row does not turn into the key of the row above
                    FlickKey(
                        labels: labels,
                        cornerHint: digit,
                        identifier: "key-\(label)",
                        page: .qwerty,
                        flick: state.flick
                    ) { typed in
                        state.inputQwerty(Self.letterFlickText(typed: typed, key: key, digit: digit))
                    }
                    .frame(width: unit)
                } else if key == "." {
                    // Only the "." on the letter page can type commonly used symbols by flicking.
                    // It is the rightmost key, so right-flick is not used (the extended display would go off screen)
                    FlickKey(labels: Self.periodFlicks, page: .qwerty, flick: state.flick) {
                        state.inputQwerty($0)
                    }
                    .frame(width: unit)
                } else {
                    LetterKey(label: label, flick: state.flick) { state.inputQwerty(key) }
                        .frame(width: unit)
                }
            }
        }
    }

    /// The row of digits above the letters (tap only)
    private var numberRow: some View { digitRow(Self.topRowDigits[...]) }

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

    /// Identifies this key to the flick display
    private final class Owner {}

    @State private var owner = Owner()

    var body: some View {
        GeometryReader { geometry in
            KeyFace(color: metrics.normalColor) {
                Text(label).font(.system(size: 22))
            }
            .foregroundStyle(Color.primary)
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
