import Foundation

/// Decides when to move to the next keyboard because the text field is for a one-time code
/// (KeyboardSettings.leavesOneTimeCodeFields). iOS offers the code it found in Messages or Mail only on its own keyboard
/// and gives other keyboards no way to read it.
///
/// It leaves every time Kanaria comes up in such a field or the focus moves to one, but only once while it is up.
/// Coming back right after leaving is no sign that the user wants Kanaria: on a device iOS itself brought it back within
/// seconds in the same field, and the keyboard cannot tell that from the globe key
struct OneTimeCodeSwitch {
    /// UITextContentType.oneTimeCode (this file also runs in the tests on Linux)
    static let contentType = "one-time-code"

    /// Whether the field the keyboard was last in was for a one-time code
    private var wasInCodeField = false

    /// The keyboard was closed: the next field counts as newly entered
    mutating func keyboardClosed() {
        wasInCodeField = false
    }

    /// Call when the keyboard has appeared and whenever the field may have changed. Returns whether to move to the next keyboard now
    mutating func shouldSwitch(contentType: String?, isOn: Bool) -> Bool {
        let isCodeField = contentType == Self.contentType
        let entered = isCodeField && !wasInCodeField
        wasInCodeField = isCodeField
        return isOn && entered
    }
}
