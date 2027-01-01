import SwiftUI
import UIKit

/// The candidate strip (the single row above the keys). Touches are handled with UIKit.
///
/// When this was built with SwiftUI gestures, only inside the real keyboard extension, pressing the upper half of the strip (about 17pt from the top of the keyboard)
/// did not respond. The touch itself reached this extension's screen (a UIKit view) and was not cancelled,
/// yet the SwiftUI gesture never began (this does not happen in an ordinary test app).
/// Receiving touches directly in a UIKit view lets us handle every touch that arrives.
struct CandidateStrip: UIViewRepresentable {
    /// The candidates to show (empty when the clipboard button is shown)
    let items: [String]
    let showsClipboard: Bool
    var clipboardTitle = "クリップボードを入力"
    /// The question before entering long clipboard text (nil: not asking). While asking, the strip shows only it and its two buttons
    var clipboardConfirmation: String? = nil
    let accent: Color
    var textColor = Color.primary
    var font = KeyFont.standard
    let onSelect: (Int) -> Void
    let onClipboard: () -> Void
    var onConfirmClipboard: () -> Void = {}
    var onCancelClipboard: () -> Void = {}

    func makeUIView(context: Context) -> CandidateStripView {
        CandidateStripView()
    }

    func updateUIView(_ view: CandidateStripView, context: Context) {
        view.onSelect = onSelect
        view.onClipboard = onClipboard
        view.onConfirmClipboard = onConfirmClipboard
        view.onCancelClipboard = onCancelClipboard
        view.accent = UIColor(accent)
        view.textColor = UIColor(textColor)
        view.font = font
        view.clipboardTitle = clipboardTitle
        view.update(items: items, showsClipboard: showsClipboard, clipboardConfirmation: clipboardConfirmation)
    }
}

final class CandidateStripView: UIView, UIScrollViewDelegate {
    var onSelect: (Int) -> Void = { _ in }
    var onClipboard: () -> Void = {}
    var onConfirmClipboard: () -> Void = {}
    var onCancelClipboard: () -> Void = {}
    var accent: UIColor = .systemBlue
    /// The candidates' color (a theme's; otherwise the system's)
    var textColor: UIColor = .label {
        didSet {
            if textColor != oldValue { content.updateTextColor() }
        }
    }

    /// The candidates' font. The clipboard button and its question stay in the system font
    var font = KeyFont.standard {
        didSet {
            guard font != oldValue else { return }
            content.reload(items: items, showsClipboard: showsClipboard, clipboardConfirmation: clipboardConfirmation)
            setNeedsLayout()
        }
    }

    /// The words on the clipboard button
    var clipboardTitle = "クリップボードを入力" {
        didSet {
            guard clipboardTitle != oldValue, showsClipboard else { return }
            content.reload(items: items, showsClipboard: showsClipboard, clipboardConfirmation: clipboardConfirmation)
            setNeedsLayout()
        }
    }

    /// Index of the clipboard button
    static let clipboardIndex = -1
    /// Indexes of the parts of the paste confirmation: the question (pressing it does nothing), "入力する" and "やめる"
    static let clipboardQuestionIndex = -2
    static let clipboardConfirmIndex = -3
    static let clipboardCancelIndex = -4
    /// If the finger moves sideways more than this, treat it as a horizontal scroll rather than a tap
    static let tapTolerance: CGFloat = 14
    /// Be lenient about vertical movement, since it is not scrolling (up to about the strip's height). Fingers tend to drift vertically when pressing
    static let verticalTolerance: CGFloat = 34
    /// The strip's background. A gray so faint it is invisible to the eye, letting the panel iOS draws show through.
    /// In the simulator, touches arrived even at near-transparent (0.001), but there are reports that touches on transparent areas do not arrive on real keyboards,
    /// so to be safe it is slightly denser than the level reported to work (0.01)
    static let touchableBackground = UIColor(white: 0.5, alpha: 0.02)

    /// Size of the candidates' text
    static let candidateSize: CGFloat = 18
    /// Space added above and below a candidate in a chosen font. A label cuts off what is drawn outside it, and some fonts
    /// (LINE Seed and the Mincho one) state a line too short for the tails of g and p
    static let fontMargin: CGFloat = 4

    private let scrollView = UIScrollView()
    private let content = CandidateStripContent()
    private var items: [String] = []
    private var showsClipboard = false
    private var clipboardConfirmation: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Self.touchableBackground
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceVertical = false
        scrollView.alwaysBounceHorizontal = false
        // Color the candidate as soon as it is touched (by default, delivery is delayed a little to tell whether it is a scroll)
        scrollView.delaysContentTouches = false
        // If the finger moves sideways and scrolling begins, cancel the touch on the candidate (scrolling does not select)
        scrollView.canCancelContentTouches = true
        scrollView.contentInsetAdjustmentBehavior = .never
        // From iOS 26, a scroll view gets a blurred edge effect where the system places something over it. In the
        // keyboard extension, iOS treats the top of the keyboard that way, and the whole strip (it is only one row
        // tall) came out hazy. The candidates scroll sideways only and nothing covers them, so turn the effect off
        ScrollEdgeEffect.hide(in: scrollView)
        scrollView.delegate = self
        scrollView.addSubview(content)
        addSubview(scrollView)
        content.strip = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(items newItems: [String], showsClipboard newShowsClipboard: Bool, clipboardConfirmation newConfirmation: String? = nil) {
        guard newItems != items || newShowsClipboard != showsClipboard || newConfirmation != clipboardConfirmation else { return }
        let firstChanged = newItems.first != items.first || newConfirmation != clipboardConfirmation
        items = newItems
        showsClipboard = newShowsClipboard
        clipboardConfirmation = newConfirmation
        content.reload(items: items, showsClipboard: showsClipboard, clipboardConfirmation: clipboardConfirmation)
        setNeedsLayout()
        layoutIfNeeded()
        if firstChanged {
            // When the candidates change, go back to the start
            scrollView.setContentOffset(.zero, animated: false)
        }
    }

    /// The list at the time the touch began (so that the same candidate is selected even if the list is replaced before release)
    var currentItems: [String] { showsClipboard || clipboardConfirmation != nil ? [] : items }
    var isShowingClipboard: Bool { showsClipboard && clipboardConfirmation == nil }
    var isAskingClipboard: Bool { clipboardConfirmation != nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Put the scroll view on a pixel boundary of the screen, even if SwiftUI placed this strip between pixels,
        // so that the candidates laid out on whole pixels inside it are drawn sharp (see CandidateStripContent.layout)
        let scale = PixelGrid.scale(of: self)
        let origin = convert(CGPoint.zero, to: nil)
        let shift = CGPoint(
            x: PixelGrid.round(origin.x, scale: scale) - origin.x,
            y: PixelGrid.round(origin.y, scale: scale) - origin.y
        )
        scrollView.frame = CGRect(x: shift.x, y: shift.y, width: bounds.width, height: bounds.height)
        content.scale = scale
        let width = content.layout(height: bounds.height)
        content.frame = CGRect(x: 0, y: 0, width: width, height: bounds.height)
        scrollView.contentSize = CGSize(width: width, height: bounds.height)
        content.updateAccessibility(visible: scrollView.bounds)
    }

    /// The position on the screen may change without the size changing, so line up with the pixels again
    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        content.updateAccessibility(visible: scrollView.bounds)
    }

    /// Whether the candidates are being scrolled by the finger or are still sliding (then a cancelled touch was a scroll, not a tap)
    var isScrolling: Bool {
        if scrollView.isDragging || scrollView.isDecelerating { return true }
        switch scrollView.panGestureRecognizer.state {
        case .began, .changed: return true
        default: return false
        }
    }
}

/// The content that lays out the candidates and receives touches. It remembers the candidate the finger landed on, and selects it if released with almost no movement
final class CandidateStripContent: UIView {
    weak var strip: CandidateStripView?

    /// One candidate. For accessibility (which tests also use), only the text part is exposed as a single element
    private final class Cell {
        let index: Int
        let label = UILabel()
        let icon: UIImageView?
        /// The small "全角" mark after a full-width candidate that looks like a half-width one (FullWidthMark)
        let mark: UILabel?
        let highlight = CALayer()
        /// How far the text is moved up to be in the middle of the strip (KeyFont.rise)
        private(set) var rise: CGFloat = 0
        /// Space to add above and below the text (CandidateStripView.fontMargin)
        private(set) var margin: CGFloat = 0
        var frame: CGRect = .zero
        /// In the candidates' color (the clipboard button and the question are in the fainter system color)
        private(set) var usesTextColor = false

        enum Kind {
            case candidate
            case clipboard
            /// The question of the paste confirmation (plain text, not a button)
            case question
            /// "入力する" / "やめる" of the paste confirmation
            case action(identifier: String, isProminent: Bool)
        }

        convenience init(index: Int, text: String, isClipboard: Bool, font: KeyFont = .standard) {
            self.init(index: index, text: text, kind: isClipboard ? .clipboard : .candidate, font: font)
        }

        init(index: Int, text: String, kind: Kind, font: KeyFont = .standard) {
            self.index = index
            label.text = text
            label.numberOfLines = 1
            if case .question = kind {
                label.font = .systemFont(ofSize: 15)
                label.textColor = .secondaryLabel
                icon = nil
                mark = nil
                label.accessibilityIdentifier = "candidate-clipboard-question"
                label.isAccessibilityElement = true
                label.accessibilityTraits = .staticText
                highlight.cornerRadius = 6
                highlight.backgroundColor = UIColor.clear.cgColor
                return
            }
            if case let .action(identifier, isProminent) = kind {
                label.font = .systemFont(ofSize: 17, weight: isProminent ? .semibold : .regular)
                usesTextColor = true
                icon = nil
                mark = nil
                label.accessibilityIdentifier = identifier
            } else if case .clipboard = kind {
                label.font = .systemFont(ofSize: 15)
                label.textColor = .secondaryLabel
                let image = UIImageView(image: UIImage(systemName: "doc.on.clipboard"))
                image.tintColor = .secondaryLabel
                image.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 15)
                icon = image
                label.accessibilityIdentifier = "candidate-clipboard"
                mark = nil
            } else {
                label.font = font.uiFont(size: CandidateStripView.candidateSize)
                rise = font.rise * CandidateStripView.candidateSize
                margin = font == .standard ? 0 : CandidateStripView.fontMargin
                usesTextColor = true
                icon = nil
                label.accessibilityIdentifier = "candidate-\(index)"
                mark = FullWidthMark.needsMark(text) ? Self.makeMark() : nil
                // The label stays the candidate's text (tests read it); VoiceOver reads the mark as the value
                label.accessibilityValue = mark == nil ? nil : FullWidthMark.label
            }
            label.isAccessibilityElement = true
            label.accessibilityTraits = .button
            highlight.cornerRadius = 6
            highlight.backgroundColor = UIColor.clear.cgColor
        }

        static func makeMark() -> UILabel {
            let mark = UILabel()
            mark.text = FullWidthMark.label
            mark.font = .systemFont(ofSize: 9, weight: .medium)
            mark.textColor = .secondaryLabel
            mark.textAlignment = .center
            mark.backgroundColor = .tertiarySystemFill
            mark.layer.cornerRadius = 3
            mark.layer.masksToBounds = true
            mark.isAccessibilityElement = false
            return mark
        }

        /// Size of the mark: the text with a little room around it
        var markSize: CGSize {
            guard let mark else { return .zero }
            let size = mark.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
            return CGSize(width: ceil(size.width) + 6, height: ceil(size.height) + 2)
        }
    }

    /// Space between the candidate's text and the "全角" mark
    private static let markGap: CGFloat = 3

    private var cells: [Cell] = []
    /// The screen's scale (pixels per point), to put the candidates on whole pixels
    var scale: CGFloat = 3

    /// When removed from the screen, the end of a touch may never arrive, so discard the record
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            trace = nil
            pressed = nil
        }
    }
    private static let cellPadding: CGFloat = 12
    private static let minCellWidth: CGFloat = 44
    private static let edgePadding: CGFloat = 4

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = false
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func reload(items: [String], showsClipboard: Bool, clipboardConfirmation: String? = nil) {
        let font = strip?.font ?? .standard
        // Keep the touch record (trace) as is even if the list changes mid-press
        for cell in cells {
            cell.label.removeFromSuperview()
            cell.icon?.removeFromSuperview()
            cell.mark?.removeFromSuperview()
            cell.highlight.removeFromSuperlayer()
        }
        if let clipboardConfirmation {
            cells = [
                Cell(index: CandidateStripView.clipboardQuestionIndex, text: clipboardConfirmation, kind: .question),
                // Cancel on the left and confirm on the right, as in iOS's own dialogs. The question sits where the clipboard button was,
                // so a second accidental tap there does nothing
                Cell(
                    index: CandidateStripView.clipboardCancelIndex, text: "やめる",
                    kind: .action(identifier: "candidate-clipboard-cancel", isProminent: false)
                ),
                Cell(
                    index: CandidateStripView.clipboardConfirmIndex, text: "入力する",
                    kind: .action(identifier: "candidate-clipboard-confirm", isProminent: true)
                ),
            ]
        } else if showsClipboard {
            cells = [Cell(index: CandidateStripView.clipboardIndex, text: strip?.clipboardTitle ?? "", isClipboard: true)]
        } else {
            cells = items.enumerated().map { Cell(index: $0.offset, text: $0.element, isClipboard: false, font: font) }
        }
        for cell in cells {
            layer.addSublayer(cell.highlight)
            if let icon = cell.icon {
                addSubview(icon)
            }
            addSubview(cell.label)
            if let mark = cell.mark {
                addSubview(mark)
            }
        }
        updateTextColor()
        pressed = nil
    }

    /// Lay out again and return the total width
    func layout(height: CGFloat) -> CGFloat {
        // Every size and position is put on whole pixels. Text measures to fractions of a point, and a label placed
        // between pixels is resampled when drawn, so the candidates came out blurred (hazy) depending on their widths
        let scale = scale
        func pixelCeil(_ size: CGSize) -> CGSize {
            CGSize(width: PixelGrid.ceil(size.width, scale: scale), height: PixelGrid.ceil(size.height, scale: scale))
        }
        func centered(_ length: CGFloat) -> CGFloat {
            PixelGrid.round((height - length) / 2, scale: scale)
        }
        var x = Self.edgePadding
        for cell in cells {
            var labelSize = pixelCeil(cell.label.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: height)))
            // The label puts its text in the middle, so the text itself stays where it was
            labelSize.height += cell.margin * 2
            let iconSize = pixelCeil(cell.icon.map { $0.sizeThatFits(CGSize(width: height, height: height)) } ?? .zero)
            let gap: CGFloat = cell.icon == nil ? 0 : 6
            let markSize = cell.markSize
            let markWidth = cell.mark == nil ? 0 : Self.markGap + markSize.width
            let contentWidth = iconSize.width + gap + labelSize.width + markWidth
            let width = PixelGrid.ceil(max(Self.minCellWidth, contentWidth + Self.cellPadding * 2), scale: scale)
            cell.frame = CGRect(x: x, y: 0, width: width, height: height)
            var contentX = x + PixelGrid.round((width - contentWidth) / 2, scale: scale)
            if let icon = cell.icon {
                icon.frame = CGRect(x: contentX, y: centered(iconSize.height), width: iconSize.width, height: iconSize.height)
                contentX += iconSize.width + gap
            }
            cell.label.frame = CGRect(
                x: contentX, y: PixelGrid.round((height - labelSize.height) / 2 - cell.rise, scale: scale),
                width: labelSize.width, height: labelSize.height
            )
            if let mark = cell.mark {
                mark.frame = CGRect(
                    x: contentX + labelSize.width + Self.markGap, y: centered(markSize.height),
                    width: markSize.width, height: markSize.height
                )
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            cell.highlight.frame = cell.frame
            CATransaction.commit()
            x += width
        }
        return x + Self.edgePadding
    }

    /// Make only the candidates visible in the strip targets of accessibility (and tests) (same as when this was built with SwiftUI).
    /// Candidates overflowing the strip become targets after they are scrolled into view
    func updateAccessibility(visible: CGRect) {
        for cell in cells {
            let isVisible = cell.frame.minX >= visible.minX - 0.5 && cell.frame.maxX <= visible.maxX + 0.5
            if cell.label.accessibilityElementsHidden == isVisible {
                cell.label.accessibilityElementsHidden = !isVisible
            }
        }
    }

    // MARK: - Colors

    func updateTextColor() {
        for cell in cells where cell.usesTextColor {
            cell.label.textColor = strip?.textColor ?? .label
        }
    }

    private var pressed: Int? {
        didSet {
            guard pressed != oldValue else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let color = (strip?.accent ?? .systemBlue).withAlphaComponent(0.3).cgColor
            for cell in cells {
                cell.highlight.backgroundColor = cell.index == pressed ? color : UIColor.clear.cgColor
            }
            CATransaction.commit()
        }
    }

    // MARK: - Touch

    /// The record of one touch. The candidate's text is only remembered here and never written to the log (only its index is)
    private struct Trace {
        var touch: UITouch
        var startTime: TimeInterval
        var delay: TimeInterval
        var start: CGPoint
        /// Position within the strip (unaffected by scrolling; for the log)
        var startInStrip: CGPoint
        var maxMoved: CGFloat = 0
        /// The maximum distance moved horizontally and vertically (decides whether it is a tap)
        var maxDX: CGFloat = 0
        var maxDY: CGFloat = 0

        mutating func move(to point: CGPoint) {
            maxMoved = max(maxMoved, hypot(point.x - start.x, point.y - start.y))
            maxDX = max(maxDX, abs(point.x - start.x))
            maxDY = max(maxDY, abs(point.y - start.y))
        }

        var isTap: Bool {
            maxDX < CandidateStripView.tapTolerance && maxDY < CandidateStripView.verticalTolerance
        }
        var index: Int?
        var items: [String]
        /// Where the touch began, relative to the keyboard's own frame (UIInputView): its y and the frame's height (for the log)
        var keyboardY: CGFloat?
        var keyboardHeight: CGFloat?

        /// Whether the touch began outside the keyboard's frame (the contents can stick out when iOS has not applied the height)
        var isOutsideKeyboard: Bool {
            guard let y = keyboardY, let height = keyboardHeight else { return false }
            return y < 0 || y > height
        }
    }

    /// A touch iOS cancels with this little movement, within this time, is still taken as a tap (see touchesCancelled)
    static let cancelledTapMovement: CGFloat = 8
    static let cancelledTapDuration: TimeInterval = 0.4

    private var trace: Trace?

    /// The keyboard's own frame (the controller's UIInputView) this strip sits in
    private func keyboardView() -> UIInputView? {
        var view = superview
        while let current = view {
            if let input = current as? UIInputView { return input }
            view = current.superview
        }
        return nil
    }

    private func cellIndex(at point: CGPoint) -> Int? {
        // Vertically, it can be pressed across the full height of the strip
        cells.first { $0.frame.minX <= point.x && point.x < $0.frame.maxX }?.index
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // If the end of the previous touch (release or cancel) never arrived, the record could stay behind
        // and cause every later touch to be ignored, so prevent that (if the finger is already up, discard the record)
        if let current = trace, current.touch.phase == .ended || current.touch.phase == .cancelled
            || current.touch.view !== self {
            KeyboardLog.add(.candidateBar, "候補の欄: 前のタッチの終わりが届いていなかったので、記録を捨てた")
            trace = nil
            pressed = nil
        }
        guard trace == nil, let touch = touches.first, let strip else { return }
        let point = touch.location(in: self)
        let index = cellIndex(at: point)
        let keyboard = keyboardView()
        trace = Trace(
            touch: touch,
            startTime: touch.timestamp,
            delay: max(0, ProcessInfo.processInfo.systemUptime - touch.timestamp),
            start: point,
            startInStrip: touch.location(in: strip),
            index: index,
            items: strip.currentItems,
            keyboardY: keyboard.map { touch.location(in: $0).y },
            keyboardHeight: keyboard?.bounds.height
        )
        pressed = index == CandidateStripView.clipboardQuestionIndex ? nil : index
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard var current = trace, touches.contains(current.touch) else { return }
        let point = current.touch.location(in: self)
        current.move(to: point)
        trace = current
        pressed = current.isTap && current.index != CandidateStripView.clipboardQuestionIndex ? current.index : nil
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard var current = trace, touches.contains(current.touch), let strip else { return }
        let point = current.touch.location(in: self)
        current.move(to: point)
        trace = nil
        pressed = nil
        finish(current, strip: strip, duration: current.touch.timestamp - current.startTime, note: "")
    }

    /// Act on a touch that ended as a release (or a cancelled touch taken as one) and write it to the log
    private func finish(_ current: Trace, strip: CandidateStripView, duration: TimeInterval, note: String) {
        let items = strip.currentItems
        let outcome: String
        if !current.isTap {
            outcome = "なぞった（スクロール扱い）"
        } else if current.index == CandidateStripView.clipboardIndex {
            if strip.isShowingClipboard {
                outcome = "クリップボードを入力"
                strip.onClipboard()
            } else {
                outcome = "離す前にクリップボードのボタンが消えたので、何もしない"
            }
        } else if current.index == CandidateStripView.clipboardConfirmIndex
                    || current.index == CandidateStripView.clipboardCancelIndex {
            let confirms = current.index == CandidateStripView.clipboardConfirmIndex
            if strip.isAskingClipboard {
                outcome = confirms ? "クリップボードを入力する" : "クリップボードの入力をやめる"
                if confirms {
                    strip.onConfirmClipboard()
                } else {
                    strip.onCancelClipboard()
                }
            } else {
                outcome = "離す前に確認が消えたので、何もしない"
            }
        } else if current.index == CandidateStripView.clipboardQuestionIndex {
            outcome = "確認の文なので、何もしない"
        } else if let index = current.index,
                  let target = CandidateTouch.resolvePressedCandidate(oldItems: current.items, oldIndex: index, newItems: items) {
            outcome = note + (target == index ? "選択" : "選択（一覧が変わったので、同じ候補の\(target)番目）")
            log(current, duration: duration, listChanged: items != current.items, outcome: outcome)
            strip.onSelect(target)
            return
        } else if current.index == nil {
            outcome = "候補のない所なので、何もしない"
        } else {
            outcome = "離す前に候補が一覧から消えたので、何もしない"
        }
        log(current, duration: duration, listChanged: items != current.items, outcome: note + outcome)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let current = trace, touches.contains(current.touch), let strip else { return }
        trace = nil
        pressed = nil
        let duration = ProcessInfo.processInfo.systemUptime - current.startTime
        // iOS sometimes cancels a plain tap on the strip right as the finger lifts (the cancel comes about when the release
        // would, with no movement). Pressing again only flashed the candidate. A cancel that did not come from scrolling,
        // with almost no movement and as short as a tap, is taken as the release it replaced
        if !strip.isScrolling, current.maxMoved < Self.cancelledTapMovement, duration < Self.cancelledTapDuration {
            finish(current, strip: strip, duration: duration, note: "iOS に取り消されたがタップとみなして")
            return
        }
        log(
            current, duration: duration, listChanged: strip.currentItems != current.items,
            outcome: "途中で取り消された（" + (strip.isScrolling ? "スクロール" : "iOS がタッチを引き取った") + "）"
        )
    }

    /// Write one touch on one line. The candidate's text is not written, only its index
    private func log(_ trace: Trace, duration: TimeInterval, listChanged: Bool, outcome: String) {
        let target: String
        if let index = trace.index {
            switch index {
            case CandidateStripView.clipboardIndex: target = "クリップボード"
            case CandidateStripView.clipboardQuestionIndex: target = "貼り付けの確認の文"
            case CandidateStripView.clipboardConfirmIndex: target = "貼り付けの確認の「入力する」"
            case CandidateStripView.clipboardCancelIndex: target = "貼り付けの確認の「やめる」"
            default: target = "候補\(index)/\(trace.items.count)"
            }
        } else {
            target = "候補なし"
        }
        KeyboardLog.add(.candidateBar,
            "候補の欄のタッチ: \(target)（x\(Int(trace.startInStrip.x)), y\(Int(trace.startInStrip.y))）"
                + " 移動\(Int(trace.maxMoved))pt \(Int(duration * 1000))ms 届くまで\(Int(trace.delay * 1000))ms"
                + (listChanged ? " 途中で一覧が変わった" : "")
                + (trace.isOutsideKeyboard ? " キーボードの枠の外（y\(Int(trace.keyboardY ?? 0))、枠の高さ\(Int(trace.keyboardHeight ?? 0))pt）" : "")
                + " → \(outcome)"
        )
    }
}

/// Snapping to the screen's pixels
enum PixelGrid {
    static func scale(of view: UIView) -> CGFloat {
        let scale = view.traitCollection.displayScale
        return scale > 0 ? scale : 1
    }

    static func round(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        (value * scale).rounded() / scale
    }

    static func ceil(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        // Allow a little error, so that a value already on a pixel is not pushed to the next one
        (value * scale - 0.001).rounded(.up) / scale
    }
}

/// Turning off the blurred edge effect that iOS 26 puts on scroll views (see CandidateStripView)
enum ScrollEdgeEffect {
    static func hide(in scrollView: UIScrollView) {
        if #available(iOS 26.0, *) {
            scrollView.topEdgeEffect.isHidden = true
            scrollView.bottomEdgeEffect.isHidden = true
            scrollView.leftEdgeEffect.isHidden = true
            scrollView.rightEdgeEffect.isHidden = true
        }
    }
}

extension View {
    /// The same for SwiftUI's ScrollView (on iOS 26 and later)
    func hidingScrollEdgeEffects() -> some View {
        modifier(HideScrollEdgeEffects())
    }
}

private struct HideScrollEdgeEffects: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: .all)
        } else {
            content
        }
    }
}
