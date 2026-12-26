import Foundation

/// Decides when to move to the next keyboard because the text field is for a one-time code
/// (KeyboardSettings.leavesOneTimeCodeFields). iOS offers the code it found in Messages or Mail only on its own keyboard
/// and gives other keyboards no way to read it.
///
/// It leaves once on entering such a field, never in the middle of typing in it. When the user comes back to Kanaria
/// right after that, they want Kanaria, so it stays, that once: the next time they enter such a field, it leaves again
struct OneTimeCodeSwitch {
    /// UITextContentType.oneTimeCode (this file also runs in the tests on Linux)
    static let contentType = "one-time-code"
    /// Coming back within this time means the user chose Kanaria
    static let returnWindow: TimeInterval = 60

    private static let lastSwitchKey = "keyboard.oneTimeCodeSwitchedAt"

    /// The keyboard's own storage, which it can write without Full Access. Kept there because iOS may end the
    /// keyboard's process while another keyboard is shown
    private let defaults: UserDefaults
    /// Whether the field the keyboard was last in was for a one-time code
    private var wasInCodeField = false
    private var isOpen = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// The keyboard was closed: the next field counts as newly entered
    mutating func keyboardClosed() {
        wasInCodeField = false
        isOpen = false
    }

    /// Call when the keyboard has appeared and whenever the field may have changed. Returns whether to move to the next keyboard now
    mutating func shouldSwitch(contentType: String?, isOn: Bool, now: Date = Date()) -> Bool {
        let isCodeField = contentType == Self.contentType
        let entered = isCodeField && !wasInCodeField
        let opened = !isOpen
        wasInCodeField = isCodeField
        isOpen = true
        guard entered || opened else { return false }
        // The last switch counts only for the first time Kanaria is shown after it, in whatever field
        let last = defaults.object(forKey: Self.lastSwitchKey) as? Date
        defaults.removeObject(forKey: Self.lastSwitchKey)
        guard isOn, entered else { return false }
        if opened, let last, (0..<Self.returnWindow).contains(now.timeIntervalSince(last)) {
            return false
        }
        defaults.set(now, forKey: Self.lastSwitchKey)
        return true
    }
}
