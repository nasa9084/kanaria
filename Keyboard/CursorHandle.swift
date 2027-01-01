import SwiftUI
import UIKit

/// The handle in the middle of the candidate strip, shown while the strip has no candidates: dragging it sideways moves the
/// cursor, and tapping the arrow at either end moves it by one character
struct CursorHandle: View {
    let state: KeyboardState
    @State private var isHeld = false
    /// How far the knob is drawn from the middle
    @State private var knobOffset: CGFloat = 0
    @Environment(\.keyMetrics) private var metrics
    @Environment(\.keyboardAccent) private var accent

    static let width: CGFloat = 104
    private static let knobSize: CGFloat = 18
    /// The knob stays between the arrows
    private static let knobRange: CGFloat = 20
    /// What the clipboard button takes at the leading edge when it is there
    static let clipboardWidth: CGFloat = 118

    /// The middle of the handle in a strip this wide: the middle, unless the clipboard button is in the way. nil: no room
    static func center(in width: CGFloat, showsClipboard: Bool) -> CGFloat? {
        let center = max(width / 2, showsClipboard ? clipboardWidth + Self.width / 2 : 0)
        return center + Self.width / 2 <= width ? center : nil
    }

    var body: some View {
        HStack(spacing: 0) {
            arrow("chevron.left")
            Spacer(minLength: 0)
            arrow("chevron.right")
        }
        .padding(.horizontal, 10)
        .frame(width: Self.width, height: 28)
        .background(Capsule().fill(metrics.backgroundTextColor.opacity(isHeld ? 0.14 : 0.07)))
        .overlay {
            Circle()
                .fill(isHeld ? accent : metrics.backgroundTextColor.opacity(0.45))
                .frame(width: Self.knobSize, height: Self.knobSize)
                .offset(x: knobOffset)
        }
        .accessibilityHidden(true)
        .frame(maxHeight: .infinity)
        .overlay {
            CursorHandleTouch(
                begin: { state.beginCursorDrag(from: $0) },
                move: { state.dragCursor($0) },
                step: { state.moveCursor($0) },
                shown: { offset in
                    state.isDraggingCursor = offset != nil
                    isHeld = offset != nil
                    withAnimation(offset == nil ? .easeOut(duration: 0.15) : nil) {
                        knobOffset = min(max(offset ?? 0, -Self.knobRange), Self.knobRange)
                    }
                }
            )
        }
    }

    private func arrow(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(metrics.backgroundTextColor.opacity(0.55))
    }
}

/// The handle in a thin row of its own between the candidates and the keys, there also while typing (then it changes the range to
/// convert, as the arrow keys do). The whole width can be dragged, since the row is too thin to aim at a small part of it.
/// A tap does nothing: it is more likely meant for a key or a candidate
struct CursorRow: View {
    let state: KeyboardState
    @State private var isHeld = false
    /// How far the finger is from where it began
    @State private var offset: CGFloat = 0
    /// Where the scale was left by the drags before (the other looks go back to the middle)
    @State private var rolled: CGFloat = 0
    @Environment(\.keyMetrics) private var metrics
    @Environment(\.keyboardAccent) private var accent

    var body: some View {
        mark
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // The keys begin a little below the row
            .offset(y: 2)
            .accessibilityHidden(true)
            .overlay {
                CursorHandleTouch(
                    begin: { state.beginCursorDrag(from: $0) },
                    move: { state.dragCursor($0) },
                    step: { state.moveCursor($0) },
                    hasArrows: false,
                    shown: { show($0) }
                )
            }
    }

    private func show(_ new: CGFloat?) {
        isHeld = new != nil
        if let new {
            offset = new
        } else if state.cursorRowLook == .scale {
            rolled += offset
            offset = 0
        } else {
            withAnimation(.easeOut(duration: 0.15)) { offset = 0 }
        }
    }

    private var textColor: Color { metrics.backgroundTextColor }
    private var markColor: Color { isHeld ? accent : textColor.opacity(0.55) }

    @ViewBuilder
    private var mark: some View {
        switch state.cursorRowLook {
        case .arrows:
            HStack(spacing: 0) {
                arrow("chevron.left")
                Spacer(minLength: 0)
                arrow("chevron.right")
            }
            .frame(width: 128)
            .overlay {
                Capsule()
                    .fill(markColor)
                    .frame(width: 4, height: min(14, state.cursorRowHeight - 4))
                    .offset(x: min(max(offset, -46), 46))
            }
        case .scale:
            CursorScale(
                offset: rolled + offset, spacing: CGFloat(KeyboardSettings.cursorSwipeStep), color: textColor, markColor: markColor
            )
        case .dots:
            CursorDots(offset: min(max(offset, -84), 84), color: textColor, markColor: markColor)
        }
    }

    private func arrow(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(textColor.opacity(0.5))
    }
}

/// A scale that goes along with the finger, one line for each character, under a mark that stays in the middle
private struct CursorScale: View {
    let offset: CGFloat
    /// The distance for one character
    let spacing: CGFloat
    let color: Color
    let markColor: Color

    /// How far from the middle the lines fade out
    private static let reach: CGFloat = 170

    var body: some View {
        Canvas { context, size in
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            let first = Int(((-Self.reach - offset) / spacing).rounded(.up))
            let last = Int(((Self.reach - offset) / spacing).rounded(.down))
            for index in first...max(first, last) {
                let x = CGFloat(index) * spacing + offset
                let height: CGFloat = index.isMultiple(of: 5) ? 8 : 5
                let line = CGRect(x: middle.x + x - 0.65, y: middle.y - height / 2, width: 1.3, height: height)
                context.fill(
                    Path(roundedRect: line, cornerRadius: 0.65), with: .color(color.opacity(0.5 * max(0, 1 - abs(x) / Self.reach)))
                )
            }
            let mark = CGRect(x: middle.x - 1.5, y: middle.y - 6.5, width: 3, height: 13)
            context.fill(Path(roundedRect: mark, cornerRadius: 1.5), with: .color(markColor))
        }
    }
}

/// A row of dots, larger near the finger
private struct CursorDots: View, Animatable {
    var offset: CGFloat
    let color: Color
    let markColor: Color

    var animatableData: CGFloat {
        get { offset }
        set { offset = newValue }
    }

    var body: some View {
        Canvas { context, size in
            for index in -9...9 {
                let x = CGFloat(index) * 12
                let nearness = max(0, 1 - abs(x - offset) / 30)
                let radius = 1.4 + 2.6 * nearness
                let dot = CGRect(x: size.width / 2 + x - radius, y: size.height / 2 - radius, width: radius * 2, height: radius * 2)
                let edge = max(0.25, 1 - abs(CGFloat(index)) / 11)
                context.fill(Path(ellipseIn: dot), with: .color(nearness > 0 ? markColor : color.opacity(0.3 * edge)))
            }
        }
    }
}

/// Receives the handle's touches with UIKit: SwiftUI's gestures do not start this near the top of the keyboard (see KeyboardView.keys)
private struct CursorHandleTouch: UIViewRepresentable {
    let begin: (CGPoint) -> KeySwipe
    let move: (Int) -> Void
    let step: (Int) -> Void
    var hasArrows = true
    let shown: (CGFloat?) -> Void

    func makeUIView(context: Context) -> CursorHandleTouchView {
        CursorHandleTouchView()
    }

    func updateUIView(_ view: CursorHandleTouchView, context: Context) {
        view.begin = begin
        view.move = move
        view.step = step
        view.hasArrows = hasArrows
        view.shown = shown
    }
}

final class CursorHandleTouchView: UIView {
    /// Makes the swipe that counts the characters
    var begin: (CGPoint) -> KeySwipe = { KeySwipe(from: $0, directions: [.sideways], step: 10) }
    /// The finger went this many characters sideways
    var move: (Int) -> Void = { _ in }
    /// An arrow was tapped
    var step: (Int) -> Void = { _ in }
    /// Whether a tap at either end is a tap on an arrow
    var hasArrows = true
    /// How far the finger is from where it began. nil: no finger
    var shown: (CGFloat?) -> Void = { _ in }

    private var tracking: UITouch?
    private var start: CGPoint = .zero
    private var swipe: KeySwipe?

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Touches on what is completely transparent may not arrive (CandidateStripView.touchableBackground)
        backgroundColor = CandidateStripView.touchableBackground
        isMultipleTouchEnabled = false
        isAccessibilityElement = true
        accessibilityIdentifier = "cursor-handle"
        accessibilityLabel = "カーソルの移動"
        accessibilityTraits = .adjustable
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Following a finger (points in this view; called by the UIKit entry points below, and directly by unit tests)

    func press(at point: CGPoint) {
        start = point
        swipe = begin(point)
        shown(0)
    }

    func drag(to point: CGPoint) {
        // Going up or down does not matter: the finger may leave the strip
        let count = swipe?.move(to: CGPoint(x: point.x, y: start.y)) ?? 0
        shown(point.x - start.x)
        if count != 0 { move(count) }
    }

    func release(at point: CGPoint) {
        drag(to: point)
        let isTap = swipe?.direction == nil
        finish()
        guard isTap, hasArrows else { return }
        if start.x < bounds.width / 3 {
            step(-1)
        } else if start.x > bounds.width * 2 / 3 {
            step(1)
        }
    }

    private func finish() {
        tracking = nil
        guard swipe != nil else { return }
        swipe = nil
        shown(nil)
    }

    // MARK: - UIKit entry points

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // The end of the previous touch may never have arrived
        if let tracking, tracking.phase == .ended || tracking.phase == .cancelled { finish() }
        guard tracking == nil, let touch = touches.first else { return }
        tracking = touch
        press(at: touch.location(in: self))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let tracking, touches.contains(tracking) else { return }
        drag(to: tracking.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let tracking, touches.contains(tracking) else { return }
        release(at: tracking.location(in: self))
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let tracking, touches.contains(tracking) else { return }
        finish()
    }

    /// The end of a touch never arrives once the view is gone
    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil { finish() }
    }

    override func accessibilityIncrement() { step(1) }
    override func accessibilityDecrement() { step(-1) }
}
