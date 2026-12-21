import Foundation

/// Symbols that can be swapped for a related one from the candidate bar right after they are typed.
/// The numbers page has only "→", so after typing it the bar offers the arrows of the other directions ("←" "↑" "↓" and so on).
/// Choosing one replaces the symbol just typed and closes the bar (it is settled, like a chosen conversion candidate)
enum SymbolVariants {
    /// Each group lists the symbols in the order shown in the bar
    private static let groups: [[String]] = [
        ["→", "←", "↑", "↓", "↔", "↕", "↗", "↘", "↙", "↖", "⇒", "⇐", "⇔"],
    ]

    /// The symbols to offer in place of `symbol` (the others of its group), or nil if it has none
    static func variants(of symbol: String) -> [String]? {
        guard let group = groups.first(where: { $0.contains(symbol) }) else { return nil }
        return group.filter { $0 != symbol }
    }
}
