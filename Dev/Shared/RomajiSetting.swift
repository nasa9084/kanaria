/// Whether QWERTY also types Japanese, in romaji (off unless turned on)
enum RomajiSetting {
    private static let storage = KanariaStorage(prefix: "keyboard")
    private static let key = "romaji"

    static var isOn: Bool {
        get { storage.defaults.bool(forKey: storage.key(key)) }
        set { storage.defaults.set(newValue, forKey: storage.key(key)) }
    }
}
