import SwiftUI

/// A row of the first list: a snippet, or a category that opens its snippets beside it
enum SnippetMenuItem: Equatable, Identifiable {
    case snippet(Snippet)
    case category(String, [Snippet])

    var id: String {
        switch self {
        case .snippet(let snippet): snippet.id.uuidString
        case .category(let name, _): "category:\(name)"
        }
    }

    /// The snippets the row opens. nil for a snippet
    var contents: [Snippet]? {
        if case .category(_, let snippets) = self { snippets } else { nil }
    }

    /// The categories first, so that the snippets in no category stay next to the globe key. When there is not room for all,
    /// the categories come before the snippets
    static func items(from snippets: [Snippet]) -> [SnippetMenuItem] {
        let maxRows = SnippetMenuLayout.maxRows
        let rows = snippets.groups.flatMap { group -> [SnippetMenuItem] in
            if let category = group.category {
                [.category(category, Array(group.snippets.prefix(maxRows)))]
            } else {
                group.snippets.map { .snippet($0) }
            }
        }
        return Array(rows.prefix(maxRows))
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
    /// Where the list is, beside the globe key
    private(set) var area = SnippetMenuLayout.Area(minX: 0, maxX: 0, bottom: 0, isLeftOfKey: false)
    private var tracker = SnippetMenuTracker()

    /// key: the globe key. minX and maxX: the limits of the list (all in whole-keyboard coordinates)
    func show(key: CGRect, minX: CGFloat, maxX: CGFloat) {
        area = SnippetMenuLayout.area(key: key, minX: minX, maxX: maxX, keyboardHeight: keyboardHeight)
        // Reload each time it opens so edits in the app are reflected immediately
        items = SnippetMenuItem.items(from: SnippetStore.load())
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
        }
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
