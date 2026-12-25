/// Touch decisions for the candidate strip (the screen-independent part; kept outside the View so it can be unit tested)
enum CandidateTouch {
    /// Which index in the list at release corresponds to the candidate at oldIndex in the list when the finger landed.
    /// If the list is unchanged, the same index. If it changed, the same position if it holds the same text, otherwise the first candidate with the same text.
    /// nil when it cannot be found (it disappeared from the list before release) and when oldIndex is outside the list
    static func resolvePressedCandidate(oldItems: [String], oldIndex: Int, newItems: [String]) -> Int? {
        guard oldItems.indices.contains(oldIndex) else { return nil }
        let item = oldItems[oldIndex]
        if newItems == oldItems {
            return oldIndex
        }
        if newItems.indices.contains(oldIndex), newItems[oldIndex] == item {
            return oldIndex
        }
        return newItems.firstIndex(of: item)
    }
}
