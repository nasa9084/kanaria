/// Whether QWERTY also types Japanese, in romaji (off unless turned on).
/// Not in KeyboardSettings.all: only Kanaria Dev has it, so it is not in data files
enum RomajiSetting {
    @KeyboardSetting("romaji")
    static var isOn: Bool
}
