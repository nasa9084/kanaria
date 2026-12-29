/// Romaji on QWERTY (off unless turned on), and the order in which the globe key goes through the keys.
/// Not in KeyboardSettings.all: only Kanaria Dev has them, so they are not in data files
enum RomajiSetting {
    @KeyboardSetting("romaji")
    static var isOn: Bool

    @KeyboardSetting(
        "boardOrder", standard: KeyboardBoard.allCases,
        saved: { $0 == KeyboardBoard.allCases ? nil : $0.map(\.rawValue) },
        value: { (names: [String]) in KeyboardBoard.order(names.compactMap(KeyboardBoard.init)) }
    )
    static var boardOrder: [KeyboardBoard]
}
