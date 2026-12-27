import SwiftUI

/// A row of the first list: a snippet, a category that opens its snippets beside it, or the switch that stops learning
enum SnippetMenuItem: Equatable, Identifiable {
    case snippet(Snippet)
    case category(String, [Snippet])
    /// Stop learning for a while, or start again (only when turned on in the settings)
    case learning(isPaused: Bool)

    var id: String {
        switch self {
        case .snippet(let snippet): snippet.id.uuidString
        case .category(let name, _): "category:\(name)"
        case .learning: "learning"
        }
    }

    /// The snippets the row opens. nil for a snippet
    var contents: [Snippet]? {
        if case .category(_, let snippets) = self { snippets } else { nil }
    }

    /// The categories first, so that the snippets in no category stay next to the globe key. When there is not room for all,
    /// the categories come before the snippets.
    /// isLearningPaused: adds the switch for learning at the far end from the globe key (nil: no switch)
    static func items(from snippets: [Snippet], isLearningPaused: Bool? = nil) -> [SnippetMenuItem] {
        let maxRows = SnippetMenuLayout.maxRows
        let rows = snippets.groups.flatMap { group -> [SnippetMenuItem] in
            if let category = group.category {
                [.category(category, Array(group.snippets.prefix(maxRows)))]
            } else {
                group.snippets.map { .snippet($0) }
            }
        }
        return Array(((isLearningPaused.map { [.learning(isPaused: $0)] } ?? []) + rows).prefix(maxRows))
    }
}

/// State of the snippet list shown by long-pressing the globe key
final class SnippetMenuModel: ObservableObject {
    @Published var isVisible = false
    @Published private(set) var items: [SnippetMenuItem] = []
    /// The rows the finger is on
    @Published private(set) var hover = SnippetMenuHover()
    /// The keyboard's height (taller while the syntax row is shown). The list stays within it
    var keyboardHeight = KeyboardView.totalHeight
    /// Whether learning is stopped now, for its row in the list (nil: the row is not offered)
    var isLearningPaused: Bool?
    /// Where the list is, beside the globe key
    private(set) var area = SnippetMenuLayout.Area(minX: 0, maxX: 0, bottom: 0, isLeftOfKey: false)
    private var tracker = SnippetMenuTracker()

    /// key: the globe key. minX and maxX: the limits of the list (all in whole-keyboard coordinates)
    func show(key: CGRect, minX: CGFloat, maxX: CGFloat) {
        area = SnippetMenuLayout.area(key: key, minX: minX, maxX: maxX, keyboardHeight: keyboardHeight)
        // Reload each time it opens so edits in the app are reflected immediately
        items = SnippetMenuItem.items(from: SnippetStore.load(), isLearningPaused: isLearningPaused)
        tracker = SnippetMenuTracker()
        hover = tracker.hover
        isVisible = true
    }

    func hide() {
        isVisible = false
        tracker = SnippetMenuTracker()
        hover = tracker.hover
    }

    func hover(at point: CGPoint) {
        tracker.move(to: point, area: area, rows: items.map { $0.contents?.count }, keyboardHeight: keyboardHeight)
        if hover != tracker.hover {
            hover = tracker.hover
        }
    }

    /// The snippet entered when the finger is lifted now. nil when it is on no row, or on a category's own row
    var selection: Snippet? {
        guard let row = hover.row, items.indices.contains(row) else { return nil }
        switch items[row] {
        case .snippet(let snippet): return snippet
        case .category(_, let snippets): return hover.contentRow.flatMap { snippets.indices.contains($0) ? snippets[$0] : nil }
        case .learning: return nil
        }
    }

    /// Whether lifting the finger now stops learning, or starts it again
    var selectsLearning: Bool {
        guard let row = hover.row, items.indices.contains(row), case .learning = items[row] else { return false }
        return true
    }

    /// The snippets of the category the finger is on, and where they are shown
    var openCategory: (snippets: [Snippet], frame: CGRect)? {
        guard let row = hover.row, items.indices.contains(row), let snippets = items[row].contents else { return nil }
        let frame = SnippetMenuLayout.contentFrame(
            area: area, rows: snippets.count, categoryRow: row, listRows: items.count, keyboardHeight: keyboardHeight
        )
        return (snippets, frame)
    }
}

/// Position of the list. Placed beside the globe key, on the side with more room, with its last row next to the key
enum SnippetMenuLayout {
    static let rowHeight: CGFloat = 38
    static let maxRows = Int((KeyboardView.totalHeight - KeyboardView.padding * 2) / rowHeight)

    struct Area: Equatable {
        var minX: CGFloat
        var maxX: CGFloat
        /// The bottom of the list, unless it has too many rows to fit above it
        var bottom: CGFloat
        var isLeftOfKey: Bool

        /// How far a point is from the list's side next to the key
        func distance(to point: CGPoint) -> CGFloat {
            isLeftOfKey ? maxX - point.x : point.x - minX
        }
    }

    static func area(key: CGRect, minX: CGFloat, maxX: CGFloat, keyboardHeight: CGFloat) -> Area {
        let padding = KeyboardView.padding
        let gap = KeyboardView.spacing
        let isLeftOfKey = key.minX - minX > maxX - key.maxX
        return Area(
            minX: isLeftOfKey ? minX + padding : key.maxX + gap,
            maxX: isLeftOfKey ? key.minX - gap : maxX - padding,
            // From the bottom row, the list reaches the bottom of the keyboard
            bottom: min(key.maxY + gap, keyboardHeight - padding),
            isLeftOfKey: isLeftOfKey
        )
    }

    static func frame(area: Area, rows: Int) -> CGRect {
        let height = CGFloat(max(rows, 1)) * rowHeight
        // From a key in an upper row, move a long list down so that it does not stick out of the top
        let bottom = max(area.bottom, KeyboardView.padding + height)
        return CGRect(x: area.minX, y: bottom - height, width: area.maxX - area.minX, height: height)
    }

    /// The row at the finger's position. nil if the finger has not reached the list
    static func index(at point: CGPoint, area: Area, rows: Int) -> Int? {
        guard rows > 0 else { return nil }
        let frame = frame(area: area, rows: rows)
        guard area.isLeftOfKey ? point.x <= frame.maxX : point.x >= frame.minX else { return nil }
        return row(at: point.y, in: frame, rows: rows)
    }

    /// Even if the finger goes above or below the list, keep the edge row selected
    static func row(at y: CGFloat, in frame: CGRect, rows: Int) -> Int {
        let row = Int(((y - frame.minY) / rowHeight).rounded(.down))
        return min(max(row, 0), rows - 1)
    }

    /// The width of the first list left visible, on the key's side, while a category is open. The category's name fits in it
    static func categoryWidth(area: Area) -> CGFloat {
        min((area.maxX - area.minX) * 0.4, 160)
    }

    /// The snippets of an open category: over the far side of the first list, starting at the category's row
    /// (moved up if they do not fit below it)
    static func contentFrame(area: Area, rows: Int, categoryRow: Int, listRows: Int, keyboardHeight: CGFloat) -> CGRect {
        let categoryWidth = categoryWidth(area: area)
        let height = CGFloat(rows) * rowHeight
        let top = frame(area: area, rows: listRows).minY + CGFloat(categoryRow) * rowHeight
        return CGRect(
            x: area.isLeftOfKey ? area.minX : area.minX + categoryWidth,
            y: max(min(top, keyboardHeight - KeyboardView.padding - height), KeyboardView.padding),
            width: area.maxX - area.minX - categoryWidth,
            height: height
        )
    }
}

/// The rows the finger is on
struct SnippetMenuHover: Equatable {
    /// The row of the first list. While it is a category's row, the category is open
    var row: Int?
    /// The row of the open category's snippets
    var contentRow: Int?
}

/// Follows the finger from the globe key through the first list into a category's snippets
struct SnippetMenuTracker {
    private(set) var hover = SnippetMenuHover()
    /// The nearest to the key the finger has been since the category opened (distance from the key's side of the list)
    private var nearest: CGFloat = 0
    /// Where the finger last was on the open category's own row
    private var lastOnRow = CGPoint.zero

    /// How far the finger must move away from the key to go into a category that opened under it. Without this, going up
    /// or down through the rows on the far side of the list would end up in the first category on the way
    static let entryDistance: CGFloat = 24

    /// rows: for each row of the first list, the number of snippets it opens (nil for a snippet)
    mutating func move(to point: CGPoint, area: SnippetMenuLayout.Area, rows: [Int?], keyboardHeight: CGFloat) {
        guard let row = SnippetMenuLayout.index(at: point, area: area, rows: rows.count) else {
            hover = SnippetMenuHover()
            return
        }
        let distance = area.distance(to: point)
        let isOverContents = distance >= SnippetMenuLayout.categoryWidth(area: area)

        if let open = hover.row, let count = rows[open] {
            let contents = SnippetMenuLayout.contentFrame(
                area: area, rows: count, categoryRow: open, listRows: rows.count, keyboardHeight: keyboardHeight
            )
            if isOverContents {
                if hover.contentRow != nil || distance - nearest >= Self.entryDistance {
                    hover.contentRow = SnippetMenuLayout.row(at: point.y, in: contents, rows: count)
                    return
                }
            } else if hover.contentRow == nil, row != open, isHeading(to: contents, at: point, area: area) {
                return
            }
            if row == open {
                hover.contentRow = nil
                nearest = min(nearest, distance)
                lastOnRow = point
                return
            }
        }

        let isFromKey = hover.row == nil
        hover = SnippetMenuHover(row: row)
        nearest = isFromKey ? 0 : distance
        lastOnRow = point
        // A quick slide can come from the key to the far side at once
        if isFromKey, isOverContents, rows[row] != nil {
            move(to: point, area: area, rows: rows, keyboardHeight: keyboardHeight)
        }
    }

    /// Whether the finger left the category's row on a diagonal way to its snippets (it is between the lines from where it
    /// left the row to the corners of the snippets). The category then stays open while the finger crosses the rows between
    private func isHeading(to contents: CGRect, at point: CGPoint, area: SnippetMenuLayout.Area) -> Bool {
        let start = area.distance(to: lastOnRow)
        let way = SnippetMenuLayout.categoryWidth(area: area) - start
        let progress = area.distance(to: point) - start
        guard way > 0, progress > 0 else { return false }
        let part = progress / way
        return point.y >= lastOnRow.y + (contents.minY - lastOnRow.y) * part
            && point.y <= lastOnRow.y + (contents.maxY - lastOnRow.y) * part
    }
}

/// The app this keyboard is contained in. Used to show that app's name even in a split-out app (the keyboard-only app)
enum ContainingApp {
    /// The name shown on the home screen. Kanaria when outside the extension (such as the test app) or when it could not be read
    static let name: String = {
        let url = Bundle.main.bundleURL
        // An extension lives in <app>.app/PlugIns/<extension>.appex
        guard url.pathExtension == "appex",
              let app = Bundle(url: url.deletingLastPathComponent().deletingLastPathComponent()),
              let name = (app.localizedInfoDictionary?["CFBundleDisplayName"]
                  ?? app.infoDictionary?["CFBundleDisplayName"]) as? String,
              !name.isEmpty
        else { return "Kanaria" }
        return name
    }()
}

/// The snippet list. The row the finger is on turns blue, and lifting enters it. A category opens its snippets beside it
struct SnippetMenu: View {
    @ObservedObject var model: SnippetMenuModel
    @Environment(\.keyboardAccent) private var accent
    @Environment(\.keyMetrics) private var metrics

    var body: some View {
        ZStack(alignment: .topLeading) {
            if model.isVisible {
                list(in: SnippetMenuLayout.frame(area: model.area, rows: model.items.count)) {
                    if model.items.isEmpty {
                        row(Text("定型文は \(ContainingApp.name) アプリで登録").foregroundStyle(Color.secondary), isHovered: false)
                    } else {
                        ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                            switch item {
                            case .snippet(let snippet):
                                row(text(snippet), isHovered: model.hover.row == index)
                            case .category(let name, _):
                                categoryRow(name, isOpen: model.hover.row == index)
                            case .learning(let isPaused):
                                row(
                                    Text("\(Image(systemName: isPaused ? "eye" : "eye.slash")) \(isPaused ? "学習を再開" : "学習を止める")"),
                                    isHovered: model.hover.row == index
                                )
                            }
                        }
                    }
                }
                if let open = model.openCategory {
                    list(in: open.frame) {
                        ForEach(Array(open.snippets.enumerated()), id: \.element.id) { index, snippet in
                            row(text(snippet), isHovered: model.hover.contentRow == index)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func list(in frame: CGRect, @ViewBuilder rows: () -> some View) -> some View {
        VStack(spacing: 0, content: rows)
            .background(metrics.panelColor)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 2)
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
    }

    private func text(_ snippet: Snippet) -> Text {
        Text(snippet.text.replacingOccurrences(of: "\n", with: "⏎"))
    }

    private func row(_ text: Text, isHovered: Bool) -> some View {
        text
            .font(.system(size: 16))
            .lineLimit(1)
            .truncationMode(.tail)
            .foregroundStyle(isHovered ? metrics.accentTextColor : metrics.backgroundTextColor)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: SnippetMenuLayout.rowHeight)
            .background(isHovered ? accent : Color.clear)
    }

    /// The name and the arrow stay on the key's side, where the open category does not cover them.
    /// The color is lighter than a snippet's: lifting the finger here enters nothing
    private func categoryRow(_ name: String, isOpen: Bool) -> some View {
        let isLeftOfKey = model.area.isLeftOfKey
        return HStack(spacing: 6) {
            if isLeftOfKey {
                Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.secondary)
            }
            Text(name)
                .font(.system(size: 16, weight: .medium))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !isLeftOfKey {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.secondary)
            }
        }
        .foregroundStyle(metrics.backgroundTextColor)
        .padding(.horizontal, 12)
        .frame(width: SnippetMenuLayout.categoryWidth(area: model.area))
        .frame(maxWidth: .infinity, alignment: isLeftOfKey ? .trailing : .leading)
        .frame(height: SnippetMenuLayout.rowHeight)
        .background(isOpen ? accent.opacity(0.25) : Color.clear)
    }
}

/// The globe key. Tap switches between flick and QWERTY, long press shows the snippet list
struct GlobeKey: View {
    let menu: SnippetMenuModel
    /// The limits of the snippet list (whole-keyboard coordinates)
    let menuMinX: CGFloat
    let menuMaxX: CGFloat
    let onTap: () -> Void
    let onMenuOpen: () -> Void
    let onSelect: (Snippet) -> Void
    let onToggleLearning: () -> Void

    @State private var isPressed = false

    /// Long-press wait time. Held by reference so it does not trigger a redraw
    private final class Touch {
        var timer: Timer?

        func stop() {
            timer?.invalidate()
            timer = nil
        }
    }

    @State private var touch = Touch()
    @Environment(\.keyMetrics) private var metrics

    var body: some View {
        GeometryReader { geometry in
            KeyFace(color: isPressed ? metrics.functionPressedColor : metrics.functionColor, isPressed: isPressed) {
                Image(systemName: "globe").font(.system(size: 18))
            }
            .foregroundStyle(metrics.functionTextColor)
            .accessibilityHidden(true)
            // Touches are received with UIKit (KeyTouch.swift). Even if the finger slides over the list, this key keeps the touch
            .overlay {
                KeyTouchSurface(
                    identifier: "globe",
                    label: "次のキーボード",
                    traits: .button,
                    kind: "地球儀キー",
                    began: { _ in
                        isPressed = true
                        touch.stop()
                        touch.timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: false) { _ in
                            menu.show(
                                key: geometry.frame(in: .named(KeyboardView.coordinateSpace)), minX: menuMinX, maxX: menuMaxX
                            )
                            onMenuOpen()
                        }
                    },
                    moved: { point, _ in
                        if menu.isVisible {
                            menu.hover(at: keyboardPoint(point, geometry))
                        }
                    },
                    ended: { _, _ in
                        touch.stop()
                        isPressed = false
                        if menu.isVisible {
                            let selected = menu.selection
                            let selectsLearning = menu.selectsLearning
                            menu.hide()
                            if let selected {
                                onSelect(selected)
                            } else if selectsLearning {
                                onToggleLearning()
                            }
                        } else {
                            onTap()
                        }
                    },
                    cancelled: {
                        touch.stop()
                        isPressed = false
                        menu.hide()
                    },
                    activate: onTap
                )
            }
        }
        .onDisappear {
            touch.stop()
            menu.hide()
        }
    }

    /// Convert a position inside the key to a position in the whole keyboard (the snippet list is laid out in whole-keyboard coordinates)
    private func keyboardPoint(_ point: CGPoint, _ geometry: GeometryProxy) -> CGPoint {
        let frame = geometry.frame(in: .named(KeyboardView.coordinateSpace))
        return CGPoint(x: frame.minX + point.x, y: frame.minY + point.y)
    }
}
