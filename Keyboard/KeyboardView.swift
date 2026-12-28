import SwiftUI
import UIKit

/// The whole keyboard. Conversion candidates on top, and below them the keys in 5 columns × 4 rows
struct KeyboardView: View {
    @ObservedObject var state: KeyboardState
    @Environment(\.colorScheme) private var colorScheme

    static let coordinateSpace = "keyboard"

    static let candidateBarHeight: CGFloat = 34
    static let keyHeight: CGFloat = 50
    /// The gap and margin the height is measured with. The keyboard is the same height in every look;
    /// the keys themselves use the chosen look's sizes (KeyMetrics), and grow or shrink to fill it
    static let spacing: CGFloat = 6
    static let padding: CGFloat = 4
    /// The height without the syntax row, with the keys at their standard height
    static let totalHeight: CGFloat = candidateBarHeight + keyHeight * 4 + spacing * 3 + padding * 2
    /// The syntax keys' row (Markdown and others), between the candidates and the keys. The keyboard grows by this much
    static let syntaxRowHeight: CGFloat = 42

    /// The QWERTY number row (when turned on in the settings). The keyboard grows by one row of keys
    static let numberRowHeight: CGFloat = keyHeight + spacing

    /// keyScale: the height of the keys chosen in the settings (1: standard). Only the rows of keys grow with it
    static func height(showsSyntaxRow: Bool, showsNumberRow: Bool = false, keyScale: CGFloat = 1) -> CGFloat {
        let keys = totalHeight - candidateBarHeight + (showsNumberRow ? numberRowHeight : 0)
        return candidateBarHeight + (showsSyntaxRow ? syntaxRowHeight : 0) + (keys * keyScale).rounded()
    }
    /// On screens wider than this (such as the inner screen of the iPhone Duo), narrow the keyboard and move it to the left, right, or center
    static let wideThreshold: CGFloat = 600
    /// The outer screen of the iPhone Duo (466pt) is wider than this and not wider than wideThreshold.
    /// Every other iPhone held upright is this wide or narrower, and always uses its full width
    static let outerThreshold: CGFloat = 440
    /// When the keys are on both sides ("both"), the space chosen for the middle shrinks before a side gets narrower than this.
    /// (The inner screen of the iPhone Duo gives a keyboard about 790pt, enough for every space that can be chosen)
    static let minSideWidth: CGFloat = 240

    /// The width of each side. Screens wider than wideThreshold always have room for two sides of minSideWidth
    static func sideWidth(in width: CGFloat, gap: CGFloat) -> CGFloat {
        max((width - gap) / 2, minSideWidth)
    }

    /// The keyboard's width and place within the width iOS gives it
    struct Placement: Equatable {
        var width: CGFloat
        var alignment: Alignment = .center
        /// The width of each side when the keys are on both sides
        var sideWidth: CGFloat?
    }

    /// Decided by the width alone, not by the device, so it follows when the device is opened, closed or turned
    static func placement(
        in width: CGFloat, wide: KeyboardSettings.WideAlignment, wideWidth: CGFloat, sideGap: CGFloat,
        outer: KeyboardSettings.WideAlignment, outerWidth: CGFloat
    ) -> Placement {
        if width > wideThreshold {
            // "Full width" and "both sides" use the whole width of a wide screen
            return Placement(
                width: wide.isNarrowed ? min(wideWidth, width) : width, alignment: wide.alignment,
                sideWidth: wide == .both ? sideWidth(in: width, gap: sideGap) : nil
            )
        }
        if width > outerThreshold, outer.isNarrowed {
            return Placement(width: min(outerWidth, width), alignment: outer.alignment)
        }
        return Placement(width: width)
    }

    /// Which part of the keys to lay out
    enum Side {
        /// The whole keyboard in one piece
        case whole
        /// On a wide screen with the keys on both sides, for typing with either thumb.
        /// The flick keys are all on each side; QWERTY is split between them
        case left, right
    }

    var body: some View {
        GeometryReader { geometry in
            let placement = Self.placement(
                in: geometry.size.width, wide: state.wideAlignment, wideWidth: state.wideWidth, sideGap: state.sideGap,
                outer: state.outerAlignment, outerWidth: state.outerWidth
            )
            content(width: placement.width, sideWidth: placement.sideWidth)
                .frame(width: placement.width)
                .frame(maxWidth: .infinity, alignment: placement.alignment)
        }
        .frame(height: state.keyboardHeight)
        // Even when iOS makes the keyboard taller than specified, align it to the top without leaving a gap above
        .frame(maxHeight: .infinity, alignment: .top)
        .background {
            if let theme = state.theme, theme.drawsBackground {
                ThemeBackground(
                    theme: theme, colors: theme.colors(isDark: colorScheme == .dark), photo: state.themePhoto,
                    cornerRadius: metrics.themeCornerRadius
                )
            }
        }
    }

    private func content(width: CGFloat, sideWidth: CGFloat?) -> some View {
        Group {
            if state.isCandidatePanelOpen {
                CandidatePanel(state: state)
                    .clipShape(panelShape)
            } else if state.isEmojiVisible {
                EmojiPicker(state: state, model: state.emoji)
                    .clipShape(panelShape)
            } else {
                keys(width: width, sideWidth: sideWidth)
            }
        }
        .frame(height: state.keyboardHeight)
        .coordinateSpace(name: Self.coordinateSpace)
        .overlay(alignment: .topLeading) {
            FlickBubble(model: state.flick)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .topLeading) {
            SnippetMenu(model: state.snippetMenu)
                .allowsHitTesting(false)
        }
        .environment(\.keyboardAccent, themeColors.map { Color(hex: $0.accent) } ?? state.accent)
        .environment(\.keyMetrics, metrics)
        .environment(\.keyFont, state.keyFont)
        .environment(\.candidateFont, state.candidateFont)
        // What follows light and dark mode (secondary text, dividers) goes by the theme's background instead, if it has one
        .environment(\.colorScheme, contentColorScheme)
    }

    /// The sizes of the keys for the chosen look
    private var metrics: KeyMetrics {
        KeyMetrics(style: state.keyStyle, theme: state.theme, isDark: colorScheme == .dark)
    }

    /// The panels fill the keyboard, so they are cut to the theme's background
    private var panelShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: state.theme?.drawsBackground == true ? metrics.themeCornerRadius : 0, style: .continuous)
    }

    private var themeColors: KeyboardTheme.Colors? { state.theme?.colors(isDark: colorScheme == .dark) }

    private var contentColorScheme: ColorScheme {
        guard let themeColors, state.theme?.drawsBackground == true else { return colorScheme }
        return ThemeColor.readableText(on: themeColors.background) == "FFFFFF" ? .dark : .light
    }

    /// Conversion candidates and keys
    ///
    /// Note: in the real keyboard extension, touching the band about 17pt from the top of the keyboard does not start SwiftUI gestures (including Button)
    /// (the touch arrives, but SwiftUI does not receive it). Pressable things placed in this band (the candidate strip, the candidate list header, and so on)
    /// must receive touches with UIKit (CandidateStrip, TouchTarget). Confirmed by the extension-e2e tests. See docs/keyboard-notes.md
    private func keys(width: CGFloat, sideWidth: CGFloat?) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if state.isLearningPaused {
                    Image(systemName: "eye.slash")
                        .font(.system(size: 14))
                        .foregroundStyle(metrics.backgroundTextColor.opacity(0.6))
                        .frame(width: 32)
                        .accessibilityElement()
                        .accessibilityLabel("学習を止めています")
                        .accessibilityIdentifier("learning-paused")
                }
                CandidateBar(state: state)
            }
            .frame(height: Self.candidateBarHeight)
            // Blend into the keyboard panel iOS draws, and draw a line at the boundary with the keys
            .overlay(alignment: .bottom) {
                Divider().padding(.horizontal, metrics.padding).allowsHitTesting(false)
            }
            if let sideWidth {
                HStack(spacing: 0) {
                    // The snippet list of each side's globe key may use the empty middle too
                    keyArea(.left, menuMinX: 0, menuMaxX: width - sideWidth)
                        .frame(width: sideWidth)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("keys-left")
                    Spacer(minLength: 0)
                    keyArea(.right, menuMinX: sideWidth, menuMaxX: width)
                        .frame(width: sideWidth)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("keys-right")
                }
            } else {
                keyArea(.whole, menuMinX: 0, menuMaxX: width)
            }
        }
    }

    /// The keys below the candidates: the whole keyboard, or one side of it.
    /// menuMinX and menuMaxX are the limits of the snippet list opened from it (whole-keyboard coordinates)
    private func keyArea(_ side: Side, menuMinX: CGFloat, menuMaxX: CGFloat) -> some View {
        VStack(spacing: 0) {
            if state.showsSyntaxRow {
                SyntaxRow(state: state)
                    .frame(height: Self.syntaxRowHeight)
            }
            GeometryReader { geometry in
                switch state.layout {
                case .flick:
                    let unit = metrics.keyWidth(in: geometry.size.width, count: 5)
                    HStack(alignment: .top, spacing: metrics.spacing) {
                        column(state.functionKeyLayout.leftColumn, menuMinX: menuMinX, menuMaxX: menuMaxX)
                            .frame(width: unit)
                        centerKeys.frame(width: unit * 3 + metrics.spacing * 2)
                        column(state.functionKeyLayout.rightColumn, menuMinX: menuMinX, menuMaxX: menuMaxX)
                            .frame(width: unit)
                    }
                case .qwerty:
                    QwertyKeys(state: state, width: geometry.size.width, side: side, menuMinX: menuMinX, menuMaxX: menuMaxX)
                }
            }
            .padding(metrics.padding)
        }
    }

    // MARK: - Left and right columns (function keys, arranged in the settings)

    private func column(_ keys: [FunctionKeyLayout.Key], menuMinX: CGFloat, menuMaxX: CGFloat) -> some View {
        VStack(spacing: metrics.spacing) {
            ForEach(keys, id: \.self) { key in
                functionKey(key, menuMinX: menuMinX, menuMaxX: menuMaxX)
            }
        }
    }

    @ViewBuilder
    private func functionKey(_ key: FunctionKeyLayout.Key, menuMinX: CGFloat, menuMaxX: CGFloat) -> some View {
        switch key {
        case .dismiss:
            FunctionKey(label: .symbol("keyboard.chevron.compact.down"), id: "dismiss") { state.dismissKeyboard() }
        case .cursorLeft:
            FunctionKey(label: .symbol("arrow.left"), id: "cursor-left") { state.moveCursor(-1) }
        case .cursorRight:
            FunctionKey(label: .symbol("arrow.right"), id: "cursor-right") { state.moveCursor(1) }
        case .switchTab:
            // Show the name of the tab it switches to when pressed
            FunctionKey(label: .text(state.nextTab.title)) { state.switchTab() }
        case .globe:
            GlobeKey(
                menu: state.snippetMenu,
                menuMinX: menuMinX,
                menuMaxX: menuMaxX,
                onTap: { state.toggleLayout() },
                onMenuOpen: { state.playSound(.function) },
                onSelect: { state.insertSnippet($0) }
            )
        case .delete:
            DeleteKey(
                flick: state.flick,
                onDelete: { state.delete() },
                onDeleteToLineStart: { state.deleteToLineStart() },
                onDeleteToLineEnd: { state.deleteToLineEnd() }
            )
        case .space:
            FunctionKey(label: .text(state.isComposing ? "変換" : "空白")) { state.space() }
        case .enter:
            FunctionKey(label: .text(state.isComposing ? "確定" : "改行"), isProminent: state.isComposing) {
                state.enter()
            }
        case .learning:
            LearningKey(state: state)
        }
    }

    // MARK: - Center 3 columns (flick keys)

    private var centerKeys: some View {
        VStack(spacing: metrics.spacing) {
            switch state.tab {
            case .kana:
                ForEach(0..<3, id: \.self) { row in
                    keyRow(KanaTable.kanaRows[row]) { state.inputKana($0) }
                }
                HStack(spacing: metrics.spacing) {
                    FlickKey(
                        labels: KanaTable.modifier, title: KanaTable.modifier[0], page: .kana, traits: .button, flick: state.flick
                    ) { label in
                        if label == KanaTable.modifier[0] {
                            state.modifyLastCharacter()
                        } else {
                            state.modifyLastCharacter(mark: label)
                        }
                    }
                    FlickKey(labels: KanaTable.wa, page: .kana, flick: state.flick) { state.inputKana($0) }
                    // The title shows every symbol of this key, so it needs no small ones in the corner
                    let punctuation = state.flickSymbols.labels(KanaTable.punctuation, page: .kana)
                    FlickKey(
                        labels: punctuation, title: FlickSymbols.punctuationTitle(punctuation), page: .kana,
                        originalCenter: KanaTable.punctuation[0], flick: state.flick
                    ) { state.inputKana($0) }
                }
            case .english:
                ForEach(0..<3, id: \.self) { row in
                    // While shifted, uppercase the key's characters too (the display while pressed is also uppercase)
                    keyRow(KanaTable.englishRows[row], showsAllLabels: true, isUppercase: state.shift != .off) {
                        state.inputFlickEnglish($0)
                    }
                }
                HStack(spacing: metrics.spacing) {
                    PressKey(
                        color: metrics.normalColor, pressedColor: metrics.pressedColor,
                        identifier: "shift", accessibilityLabel: "シフト",
                        action: { state.toggleShift() }
                    ) {
                        Image(systemName: shiftSymbol).font(.system(size: 20))
                    }
                    symbolKey(KanaTable.quotes)
                    symbolKey(KanaTable.englishPunctuation)
                }
            case .number:
                ForEach(0..<3, id: \.self) { row in
                    keyRow(KanaTable.numberRows[row], showsFlickHints: true) { state.inputDirect($0) }
                }
                HStack(spacing: metrics.spacing) {
                    symbolKey(KanaTable.brackets)
                    FlickKey(
                        labels: state.flickSymbols.labels(KanaTable.zero, page: .number), showsFlickHints: true,
                        page: .number, flick: state.flick
                    ) { state.inputDirect($0) }
                    symbolKey(KanaTable.dots)
                }
            }
        }
    }

    /// The page of the flick keys now shown, for their sensitivity settings
    private var sensitivityPage: FlickSensitivity.Page {
        switch state.tab {
        case .kana: .kana
        case .english: .english
        case .number: .number
        }
    }

    private var shiftSymbol: String {
        switch state.shift {
        case .off: "shift"
        case .once: "shift.fill"
        case .locked: "capslock.fill"
        }
    }

    /// A key of symbols at the bottom of the English and numbers pages, with all of them on the key
    private func symbolKey(_ original: [String]) -> some View {
        let labels = state.flickSymbols.labels(original, page: sensitivityPage)
        return FlickKey(
            labels: labels, title: FlickSymbols.symbolKeyTitle(labels), page: sensitivityPage,
            originalCenter: original[0], flick: state.flick
        ) { state.inputDirect($0) }
    }

    /// keys: the characters without the changes made in the settings, which are put in here.
    /// showsAllLabels: lay out the characters for every direction on the key (for example the letter key "abc")
    private func keyRow(
        _ keys: [[String]], showsAllLabels: Bool = false, showsFlickHints: Bool = false, isUppercase: Bool = false,
        action: @escaping (String) -> Void
    ) -> some View {
        HStack(spacing: metrics.spacing) {
            ForEach(keys, id: \.self) { original in
                let changed = state.flickSymbols.labels(original, page: sensitivityPage)
                let labels = isUppercase ? changed.map { $0.uppercased() } : changed
                FlickKey(
                    labels: labels, title: showsAllLabels ? labels.joined() : nil,
                    showsFlickHints: showsFlickHints,
                    cornerHint: state.tab == .kana && state.flickSymbolHints ? FlickSymbols.kanaHint(labels) : nil,
                    page: sensitivityPage, originalCenter: original[0], flick: state.flick, action: action
                )
            }
        }
    }
}

// MARK: - Conversion candidates

/// The candidate strip. Its content and touch handling are in UIKit (CandidateStrip.swift)
struct CandidateBar: View {
    @ObservedObject var state: KeyboardState
    @Environment(\.keyboardAccent) private var accent
    @Environment(\.keyMetrics) private var metrics

    var body: some View {
        // When there are no candidates or completions, show a button to enter the clipboard's text
        let showsClipboard = state.barItems.isEmpty && !state.isComposing && state.canInsertClipboard
        // Long clipboard text asks first (KeyboardState.insertClipboard)
        let confirmation = state.pendingClipboard.map { ClipboardConfirmation.message(characterCount: $0.count) }
        CandidateStrip(
            items: showsClipboard || confirmation != nil ? [] : state.barItems,
            showsClipboard: showsClipboard,
            clipboardConfirmation: confirmation,
            accent: accent,
            textColor: metrics.backgroundTextColor,
            font: state.candidateFont,
            onSelect: { state.tapBarItem($0) },
            onClipboard: { state.insertClipboard() },
            onConfirmClipboard: { state.confirmClipboard() },
            onCancelClipboard: { state.cancelClipboardConfirmation() }
        )
    }
}

/// The question shown in the candidate strip before entering long clipboard text
enum ClipboardConfirmation {
    static func message(characterCount: Int) -> String {
        "\(characterCount.formatted())文字を入力しますか？"
    }
}

// MARK: - Keys

enum KeyColor {
    /// Function keys in the iOS gray, for the panels drawn over the keys (emoji tabs, candidate list)
    static let function = dynamic(
        light: UIColor(red: 0.67, green: 0.70, blue: 0.75, alpha: 1), dark: UIColor(white: 0.27, alpha: 1)
    )

    // Standard (KeyMetrics.standard)
    static let softNormal = dynamic(light: rgb(0xFFFFFF), dark: rgb(0x55585E))
    static let softFunction = dynamic(light: rgb(0xD2D6DD), dark: rgb(0x37393E))
    /// The character key being pressed: a shade darker, as it also shrinks a little
    static let softPressed = dynamic(light: rgb(0xE3E7EE), dark: rgb(0x6C7077))
    /// The function key being pressed: it brightens to the character keys' color
    static let softFunctionPressed = dynamic(light: rgb(0xFFFFFF), dark: rgb(0x55585E))
    static let softShadowNear = dynamic(
        light: UIColor(red: 20 / 255, green: 30 / 255, blue: 50 / 255, alpha: 0.12), dark: UIColor(white: 0, alpha: 0.45)
    )
    /// Only in light mode: on the dark background a wide shadow reads as a smudge
    static let softShadowFar = dynamic(
        light: UIColor(red: 20 / 255, green: 30 / 255, blue: 50 / 255, alpha: 0.08), dark: UIColor(white: 0, alpha: 0)
    )

    // Flat (KeyMetrics.flat)
    static let flatNormal = dynamic(light: rgb(0xFFFFFF), dark: rgb(0x3A3A3C))
    /// A light gray (#F0F1F4), a step brighter than the keyboard background (about #E5E5EA) so it reads as a key
    static let flatFunction = dynamic(light: rgb(0xF0F1F4), dark: rgb(0x2C2C2E))
    static let flatPressed = dynamic(light: rgb(0xD3D7DE), dark: rgb(0x5A5A5E))
    static let flatFunctionPressed = dynamic(light: rgb(0xFFFFFF), dark: rgb(0x3A3A3C))

    // Outline (KeyMetrics.outline). The function keys have no fill
    /// "No fill" for the function keys: a gray too faint to see. On a real keyboard, touches on fully transparent areas
    /// do not arrive, so a clear key reacted only on its label (as in the candidate strip, CandidateStripView.touchableBackground)
    static let outlineFunction = Color(uiColor: CandidateStripView.touchableBackground)
    /// Behind every key, so that its whole frame takes touches (see KeyFace)
    static let touchable = Color(uiColor: CandidateStripView.touchableBackground)
    static let outlineNormal = dynamic(light: rgb(0xFFFFFF), dark: rgb(0x222326))
    static let outlineLine = dynamic(light: UIColor(white: 0, alpha: 0.14), dark: UIColor(white: 1, alpha: 0.16))

    private static func dynamic(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }

    private static func rgb(_ hex: Int) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1
        )
    }
}

/// The key's appearance: a plate in the chosen look (KeyMetrics), with its shadow or line.
/// While pressed it can shrink a little, or be tinted with the keyboard's color
struct KeyFace<Content: View>: View {
    let color: Color
    var isPressed = false
    @ViewBuilder let content: Content
    @Environment(\.keyMetrics) private var metrics
    @Environment(\.keyboardAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous)
        plate(shape)
            .overlay {
                if isPressed && metrics.tintsPressedKey {
                    shape.fill(accent.opacity(0.18))
                }
            }
            .overlay {
                if metrics.borderWidth > 0 {
                    shape.strokeBorder(
                        isPressed && metrics.tintsPressedKey ? accent : metrics.borderColor, lineWidth: metrics.borderWidth
                    )
                }
            }
            .overlay { content }
            .scaleEffect(isPressed && !reduceMotion ? metrics.pressedScale : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: isPressed)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // The plate's rounded corners are transparent, and on a keyboard touches on fully transparent areas do not
            // arrive (contentShape does not change that). Fill the whole key with a gray too faint to see, so a touch
            // near a corner still presses the key (the corners of the keyboard, such as return and the globe)
            .background(KeyColor.touchable)
            .contentShape(Rectangle())
    }

    @ViewBuilder
    private func plate(_ shape: RoundedRectangle) -> some View {
        switch metrics.shadow {
        case .none:
            shape.fill(color)
        case .soft:
            shape.fill(color)
                .shadow(color: KeyColor.softShadowFar, radius: 3, x: 0, y: 2)
                .shadow(color: KeyColor.softShadowNear, radius: 0.5, x: 0, y: 1)
        }
    }
}

/// State of the flick key while being pressed
struct FlickPreview: Equatable {
    /// The key's position (in whole-keyboard coordinates)
    var frame: CGRect
    /// 0: center, 1: left, 2: up, 3: right, 4: down
    var direction: Int
    /// The character entered when the finger lifts
    var text: String
}

/// Conveys the state of the keys being pressed to the overlay display (FlickBubble).
/// With two thumbs, the next key is often pressed before the previous one is released, so each pressed key has its own display.
/// Kept separate from KeyboardState so the whole keyboard does not have to be redrawn
final class FlickModel: ObservableObject {
    struct Entry: Identifiable, Equatable {
        /// The key it belongs to
        let id: ObjectIdentifier
        var preview: FlickPreview
    }

    /// In the order the keys were pressed
    @Published private(set) var entries: [Entry] = []

    /// The display of the key pressed last
    var preview: FlickPreview? { entries.last?.preview }

    /// owner: an object the key keeps while it is on screen
    func update(_ next: FlickPreview?, for owner: AnyObject) {
        let id = ObjectIdentifier(owner)
        let index = entries.firstIndex { $0.id == id }
        switch (index, next) {
        case (let index?, let next?):
            if entries[index].preview != next {
                entries[index].preview = next
            }
        case (let index?, nil):
            entries.remove(at: index)
        case (nil, let next?):
            entries.append(Entry(id: id, preview: next))
        case (nil, nil):
            break
        }
    }

    /// Release everything held (when the keyboard terminates)
    func reset() {
        entries = []
    }
}

/// A key that enters characters in 5 directions by flicking
struct FlickKey: View {
    /// [center, left, up, right, down]
    let labels: [String]
    /// The character shown on the key (the center character if omitted)
    var title: String?
    /// Lay out small the characters entered by flicking, below the center character
    var showsFlickHints = false
    /// Small characters in the top right corner (the digit of a QWERTY top-row key, the symbols entered by flicking)
    var cornerHint: String?
    /// For accessibility and tests ("flick-<center character>" if omitted)
    var identifier: String?
    /// The page the key is on, for its flick sensitivity setting (nil: only the setting for all keys applies)
    var page: FlickSensitivity.Page?
    /// The key's own center character when another symbol may have been put there in the settings (labels[0] if omitted).
    /// The sensitivity setting stays with the key
    var originalCenter: String?
    /// For accessibility and tests
    var traits: UIAccessibilityTraits = []
    let flick: FlickModel
    let action: (String) -> Void

    /// The position where the press began. Held by reference so it does not trigger a redraw
    private final class Touch {
        var start: CGPoint?
        /// The distance that counts as a flick. Reloaded from settings at the start of a press, so a change applies right away
        var threshold = FlickDirection.defaultThreshold
        /// When the press began (system uptime, in seconds)
        var startTime: TimeInterval = 0
        /// The time (ms) within which a press counts as a tap a little past the threshold (QuickTap; 0 is off). Reloaded per press
        var quickTapTime = QuickTap.defaultTime

        /// The distance that counts as a flick now (longer while the press is still short enough to be a quick tap)
        var currentThreshold: CGFloat {
            let elapsed = ProcessInfo.processInfo.systemUptime - startTime
            return CGFloat(QuickTap.flickDistance(Double(threshold), elapsed: elapsed, time: quickTapTime))
        }
    }

    /// The key's ID for its own sensitivity setting
    private var sensitivityID: String? {
        page.map { FlickSensitivity.keyID(page: $0, center: originalCenter ?? labels[0]) }
    }

    @State private var touch = Touch()
    @Environment(\.keyMetrics) private var metrics
    @Environment(\.keyFont) private var keyFont

    var body: some View {
        GeometryReader { geometry in
            KeyFace(color: metrics.normalColor) {
                if showsFlickHints {
                    VStack(spacing: 0) {
                        Text(labels[0])
                            .font(keyFont, size: 22)
                        Text(labels.dropFirst().filter { !$0.isEmpty }.joined(separator: " "))
                            .font(keyFont, size: 10)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                } else {
                    Text(title ?? labels[0])
                        .font(keyFont, size: title == nil ? 22 : 17)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            .foregroundStyle(metrics.textColor)
            .overlay(alignment: .topTrailing) {
                if let cornerHint {
                    Text(cornerHint)
                        .font(keyFont, size: 10)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(metrics.secondaryTextColor)
                        .padding(.top, 3)
                        .padding(.horizontal, 4)
                }
            }
            .accessibilityHidden(true)
            // Touches are received with UIKit (KeyTouch.swift). To accessibility and tests, this looks like a single key
            .overlay {
                KeyTouchSurface(
                    identifier: identifier ?? "flick-\(labels[0])",
                    label: title ?? labels[0],
                    traits: traits,
                    kind: "フリックキー",
                    began: { point in
                        touch.start = point
                        touch.threshold = CGFloat(KeyboardSettings.flickDistance(for: sensitivityID))
                        touch.quickTapTime = KeyboardSettings.quickTapTime
                        touch.startTime = ProcessInfo.processInfo.systemUptime
                        show(point, geometry)
                    },
                    moved: { point, _ in show(point, geometry) },
                    ended: { point, _ in
                        let direction = FlickDirection.index(
                            from: touch.start ?? point, to: point, labels: labels, threshold: touch.currentThreshold
                        )
                        touch.start = nil
                        flick.update(nil, for: touch)
                        action(labels[direction])
                    },
                    cancelled: {
                        touch.start = nil
                        flick.update(nil, for: touch)
                    },
                    commitsCancelledFlick: true,
                    // Stay well past the flick distance, as with the default (24pt for 16pt)
                    cancelledFlickDistance: { max(KeyTouchView.cancelledFlickDistance, touch.threshold + 8) },
                    activate: { action(labels[0]) }
                )
            }
        }
        // The end of the touch may never arrive when the key leaves the screen
        .onDisappear { flick.update(nil, for: touch) }
    }

    private func show(_ point: CGPoint, _ geometry: GeometryProxy) {
        let direction = FlickDirection.index(from: touch.start ?? point, to: point, labels: labels, threshold: touch.currentThreshold)
        flick.update(FlickPreview(
            frame: geometry.frame(in: .named(KeyboardView.coordinateSpace)),
            direction: direction,
            text: labels[direction]
        ), for: touch)
    }
}

/// The display overlaid on the flick key being pressed.
/// It turns blue when pressed, and when flicked it extends to the adjacent cell in that direction
struct FlickBubble: View {
    @ObservedObject var model: FlickModel
    @Environment(\.keyboardAccent) private var accent
    @Environment(\.keyMetrics) private var metrics
    @Environment(\.keyFont) private var keyFont

    var body: some View {
        GeometryReader { geometry in
            ForEach(model.entries) { entry in
                let preview = entry.preview
                let cell = Self.targetCell(preview, spacing: metrics.spacing, keyboardWidth: geometry.size.width)
                let shape = preview.frame.union(cell)
                RoundedRectangle(cornerRadius: metrics.cornerRadius)
                    .fill(accent)
                    .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
                    .frame(width: shape.width, height: shape.height)
                    .position(x: shape.midX, y: shape.midY)
                Text(preview.text)
                    .font(keyFont, size: preview.text.count > 1 ? 20 : 28, weight: .medium)
                    .foregroundStyle(metrics.accentTextColor)
                    .position(x: cell.midX, y: cell.midY)
            }
        }
    }

    /// The cell that shows the character to be entered (adjacent in the flicked direction; the key itself if center).
    /// spacing is the gap between keys in the chosen look, so the cell lands on the neighboring key
    static func targetCell(_ preview: FlickPreview, spacing: CGFloat, keyboardWidth: CGFloat = .infinity) -> CGRect {
        let frame = preview.frame
        let stepX = frame.width + spacing
        let stepY = frame.height + spacing
        var cell: CGRect
        switch preview.direction {
        case 1: cell = frame.offsetBy(dx: -stepX, dy: 0)
        case 2: cell = frame.offsetBy(dx: 0, dy: -stepY)
        case 3: cell = frame.offsetBy(dx: stepX, dy: 0)
        case 4: cell = frame.offsetBy(dx: 0, dy: stepY)
        default: cell = frame
        }
        // When flicking the top row upward, keep it from sticking out of the keyboard
        let top: CGFloat = 2
        if cell.minY < top {
            cell = CGRect(x: cell.minX, y: top, width: cell.width, height: cell.maxY - top)
        }
        // A key at the left or right end flicked outward (a symbol chosen in the settings) has no neighbor there:
        // show the character over the key itself, or it would be off the screen
        if cell.minX < 0 || cell.maxX > keyboardWidth {
            cell = frame
        }
        return cell
    }
}

/// Stops learning for a while, and starts it again (only when put on the keyboard in the settings)
struct LearningKey: View {
    @ObservedObject var state: KeyboardState

    var body: some View {
        FunctionKey(
            label: .symbol(state.isLearningPaused ? "eye.slash" : "eye"), isProminent: state.isLearningPaused, id: "learning-pause"
        ) {
            state.toggleLearningPause()
        }
    }
}

/// Function keys (tab switch, space, return, and so on)
struct FunctionKey: View {
    enum Label {
        case text(String)
        case symbol(String)
    }

    let label: Label
    var isProminent = false
    /// The name for tests to find it by (can be omitted for character keys, which can be found by their character)
    var id: String?
    let action: () -> Void
    @Environment(\.keyboardAccent) private var accent
    @Environment(\.keyMetrics) private var metrics
    @Environment(\.keyFont) private var keyFont

    var body: some View {
        PressKey(
            color: isProminent ? accent : metrics.functionColor,
            pressedColor: isProminent ? accent.opacity(0.6) : metrics.functionPressedColor,
            textColor: isProminent ? metrics.accentTextColor : metrics.functionTextColor,
            identifier: id,
            accessibilityLabel: accessibilityText,
            action: action
        ) {
            switch label {
            case .text(let text):
                Text(text).font(keyFont, size: 15).lineLimit(1).minimumScaleFactor(0.6)
            case .symbol(let name):
                Image(systemName: name).font(.system(size: 18))
            }
        }
    }

    /// The name read aloud
    private var accessibilityText: String {
        switch label {
        case .text(let text):
            return text
        case .symbol(let name):
            return Self.symbolNames[name] ?? name
        }
    }

    private static let symbolNames: [String: String] = [
        "keyboard.chevron.compact.down": "キーボードを閉じる",
        "arrow.left": "左へ",
        "arrow.right": "右へ",
        "arrow.left.to.line": "範囲を縮める",
        "arrow.right.to.line": "範囲を伸ばす",
        "return": "改行",
        "shift": "シフト",
        "shift.fill": "シフト",
        "capslock.fill": "大文字のまま",
        "face.smiling": "絵文字",
        "eye": "学習を止める",
        "eye.slash": "学習を再開",
    ]
}

/// A key-shaped button. It changes color while pressed
struct KeyButtonStyle: ButtonStyle {
    let color: Color
    let pressedColor: Color
    let textColor: Color

    func makeBody(configuration: Configuration) -> some View {
        KeyFace(color: configuration.isPressed ? pressedColor : color, isPressed: configuration.isPressed) {
            configuration.label
        }
        .foregroundStyle(textColor)
    }
}

/// The delete key. Tap deletes one character, hold deletes continuously, flick left deletes to the start of the line, flick up deletes to the end of the line
struct DeleteKey: View {
    let flick: FlickModel
    let onDelete: () -> Void
    let onDeleteToLineStart: () -> Void
    let onDeleteToLineEnd: () -> Void

    /// State while pressed. Held by reference so it does not trigger a redraw
    private final class Touch {
        var start: CGPoint?
        /// The distance that counts as a line-delete flick. Reloaded from settings at the start of a press
        var threshold = CGFloat(KeyboardSettings.deleteFlickDistance)
        /// Whether continuous deletion by holding has started (if so, do not delete again when the finger lifts)
        var didRepeat = false
        var timer: Timer?

        func stopRepeat() {
            timer?.invalidate()
            timer = nil
        }
    }

    @State private var touch = Touch()
    @Environment(\.keyMetrics) private var metrics

    var body: some View {
        GeometryReader { geometry in
            KeyFace(color: metrics.functionColor) {
                Image(systemName: "delete.left").font(.system(size: 18))
            }
            .foregroundStyle(metrics.functionTextColor)
            .accessibilityHidden(true)
            .overlay {
                KeyTouchSurface(
                    identifier: "delete",
                    label: "削除",
                    traits: .button,
                    kind: "削除キー",
                    began: { point in
                        touch.start = point
                        touch.didRepeat = false
                        touch.threshold = CGFloat(KeyboardSettings.deleteFlickDistance)
                        startRepeat()
                        show(direction: 0, geometry)
                    },
                    moved: { point, _ in
                        let direction = flickDirection(from: touch.start ?? point, to: point)
                        if direction != 0 {
                            touch.stopRepeat()
                        }
                        show(direction: direction, geometry)
                    },
                    ended: { point, _ in
                        touch.stopRepeat()
                        flick.update(nil, for: touch)
                        let direction = flickDirection(from: touch.start ?? point, to: point)
                        touch.start = nil
                        switch direction {
                        case 1: onDeleteToLineStart()
                        case 2: onDeleteToLineEnd()
                        default:
                            if !touch.didRepeat {
                                onDelete()
                            }
                        }
                    },
                    cancelled: {
                        touch.stopRepeat()
                        touch.start = nil
                        flick.update(nil, for: touch)
                    },
                    activate: onDelete
                )
            }
        }
        .onDisappear {
            touch.stopRepeat()
            flick.update(nil, for: touch)
        }
    }

    private func show(direction: Int, _ geometry: GeometryProxy) {
        flick.update(FlickPreview(
            frame: geometry.frame(in: .named(KeyboardView.coordinateSpace)),
            direction: direction,
            text: direction == 1 ? "行頭" : direction == 2 ? "行末" : "⌫"
        ), for: touch)
    }

    /// 0: no flick, 1: left, 2: up
    private func flickDirection(from start: CGPoint, to location: CGPoint) -> Int {
        let (dx, dy) = (location.x - start.x, location.y - start.y)
        // Line deletion cannot be undone, so require moving longer than for character keys (the distance is set in the app)
        guard max(abs(dx), abs(dy)) >= touch.threshold else { return 0 }
        if abs(dx) > abs(dy) {
            return dx < 0 ? 1 : 0
        }
        return dy < 0 ? 2 : 0
    }

    /// Wait a bit, then delete continuously
    private func startRepeat() {
        touch.stopRepeat()
        let touch = touch
        touch.timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { _ in
            touch.didRepeat = true
            onDelete()
            touch.timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { _ in
                onDelete()
            }
        }
    }
}

// MARK: - Colors

private struct KeyboardAccentKey: EnvironmentKey {
    static let defaultValue = Color(hex: KeyboardSettings.defaultAccentColor)
}

extension EnvironmentValues {
    /// Colors for flick display, candidate selection, and the confirm key
    var keyboardAccent: Color {
        get { self[KeyboardAccentKey.self] }
        set { self[KeyboardAccentKey.self] = newValue }
    }
}
