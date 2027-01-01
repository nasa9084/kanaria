import SwiftUI

/// The candidates beside the keys, on a wide screen with the keys on one side (KeyboardSettings.WideAlignment.candidatesRight / Left).
/// The keys stay on screen while choosing: "convert" selects the next candidate here instead of opening CandidatePanel
struct CandidateList: View {
    @ObservedObject var state: KeyboardState
    let width: CGFloat
    @Environment(\.keyMetrics) private var metrics
    @Environment(\.candidateFont) private var candidateFont
    @Environment(\.keyboardAccent) private var accent

    private static let rowHeight: CGFloat = 46
    private static let gap: CGFloat = 4
    /// The top including the padding. Scrolling to the first row would cut the padding, and the first row would sit higher than the keys
    private static let topID = "top"

    var body: some View {
        let items = state.barItems
        let innerWidth = max(width - metrics.padding * 2, 0)
        let rows = CandidateRows.rows(items, width: innerWidth)
        ScrollViewReader { reader in
            ScrollView(.vertical) {
                LazyVStack(spacing: Self.gap) {
                    ForEach(rows) { row in
                        HStack(spacing: Self.gap) {
                            ForEach(row.items, id: \.self) { index in
                                cell(items[index], index: index)
                                    // The list can change while a finger is on it (the other thumb types on): a candidate replaced
                                    // by another then loses the press, instead of the other one being chosen
                                    .id("\(index)-\(items[index])")
                            }
                            ForEach(0..<row.emptyColumns, id: \.self) { _ in
                                Color.clear.frame(maxWidth: .infinity)
                            }
                        }
                        .frame(height: Self.rowHeight)
                        .id(row.id)
                    }
                }
                .padding(metrics.padding)
                .id(Self.topID)
            }
            .hidingScrollEdgeEffects()
            // Touches between the candidates scroll too (see CandidateStripView.touchableBackground)
            .background(KeyColor.touchable)
            .onChange(of: items) {
                reader.scrollTo(Self.topID, anchor: .top)
            }
            .onChange(of: state.selectedCandidate) { _, selected in
                if let selected, let row = rows.first(where: { $0.items.contains(selected) }) {
                    if row.id == 0 {
                        reader.scrollTo(Self.topID, anchor: .top)
                    } else {
                        reader.scrollTo(row.id)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("candidate-list")
    }

    private func cell(_ text: String, index: Int) -> some View {
        let isSelected = state.selectedCandidate == index
        let shape = RoundedRectangle(cornerRadius: min(metrics.cornerRadius, 9), style: .continuous)
        return Button {
            state.tapBarItem(index)
        } label: {
            HStack(spacing: 4) {
                Text(text)
                    .font(candidateFont, size: CandidateRows.fontSize)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if FullWidthMark.needsMark(text) {
                    FullWidthMarkView(isSelected: isSelected)
                }
            }
            .foregroundStyle(isSelected ? metrics.accentTextColor : metrics.textColor)
            .padding(.horizontal, CandidateRows.cellPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(isSelected ? accent : metrics.normalColor, in: shape)
            .overlay {
                if metrics.borderWidth > 0 {
                    shape.strokeBorder(metrics.borderColor, lineWidth: metrics.borderWidth)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("candidate-\(index)")
        .accessibilityLabel(text)
        .accessibilityValue(FullWidthMark.needsMark(text) ? FullWidthMark.label : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The text being typed, with the range to convert in color (above the candidates in CandidatePanel and CandidateList)
struct ComposingTextView: View {
    @ObservedObject var state: KeyboardState
    @Environment(\.keyMetrics) private var metrics
    @Environment(\.candidateFont) private var candidateFont
    @Environment(\.keyboardAccent) private var accent

    var body: some View {
        let rest = String(state.composingText.dropFirst(state.targetText.count))
        (Text(state.targetText).foregroundStyle(metrics.accentTextColor) + Text(rest).foregroundStyle(metrics.backgroundTextColor))
            .font(candidateFont, size: 18)
            .lineLimit(1)
            .background(alignment: .leading) {
                // Only the range part gets a background
                Text(state.targetText)
                    .font(candidateFont, size: 18)
                    .foregroundStyle(.clear)
                    .background(accent)
            }
            .padding(.horizontal, 10)
    }
}
