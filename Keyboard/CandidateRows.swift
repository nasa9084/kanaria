import Foundation

/// How the candidates beside the keys are laid out in rows (CandidateList): short ones side by side, one too long for that on a row of its own
enum CandidateRows {
    static let fontSize: CGFloat = 20
    /// The room on each side of a candidate's text
    static let cellPadding: CGFloat = 10
    private static let minColumnWidth: CGFloat = 150

    static func columns(in width: CGFloat) -> Int {
        max(1, Int(width / minColumnWidth))
    }

    struct Row: Equatable, Identifiable {
        /// The first item's index
        var id: Int { items.lowerBound }
        var items: Range<Int>
        /// How many more would fit beside them
        var emptyColumns = 0
    }

    /// The items in rows, in order
    static func rows(_ items: [String], width: CGFloat) -> [Row] {
        let columns = columns(in: width)
        let room = width / CGFloat(columns) - cellPadding * 2
        var rows: [Row] = []
        /// Where the row being filled starts
        var start = 0
        func endRow(at end: Int) {
            if start < end { rows.append(Row(items: start..<end, emptyColumns: columns - (end - start))) }
            start = end
        }
        for (index, item) in items.enumerated() {
            guard textWidth(item) <= room else {
                endRow(at: index)
                rows.append(Row(items: index..<index + 1))
                start = index + 1
                continue
            }
            if index + 1 - start == columns { endRow(at: index + 1) }
        }
        endRow(at: items.count)
        return rows
    }

    /// About how wide the text is: half of the font's size for a character of ASCII or half-width katakana, all of it for the others.
    /// Close enough, as a candidate a little too wide shrinks
    private static func textWidth(_ text: String) -> CGFloat {
        text.unicodeScalars.reduce(0) { width, scalar in
            width + (scalar.isASCII || (0xFF61...0xFF9F).contains(scalar.value) ? fontSize * 0.55 : fontSize)
        }
    }
}
