@_exported import Foundation

// What KeyboardState uses of UIKit, so that it builds on Linux

public enum UIKeyboardType {
    case `default`, asciiCapable, numbersAndPunctuation, URL, numberPad, phonePad, namePhonePad, emailAddress, decimalPad, twitter
    case webSearch, asciiCapableNumberPad
}

public struct UITextContentType: RawRepresentable, Hashable {
    public static let password = Self(rawValue: "password")
    public static let newPassword = Self(rawValue: "new-password")
    public static let oneTimeCode = Self(rawValue: "one-time-code")
    public static let creditCardNumber = Self(rawValue: "cc-number")
    public static let username = Self(rawValue: "username")
    public static let emailAddress = Self(rawValue: "email")

    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
}

public final class UITextInputMode {}

public protocol UITextDocumentProxy: AnyObject {
    var documentContextBeforeInput: String? { get }
    var documentContextAfterInput: String? { get }
    var selectedText: String? { get }
    var textContentType: UITextContentType! { get }
    var keyboardType: UIKeyboardType { get }
    var documentIdentifier: UUID { get }
    var hasText: Bool { get }

    func adjustTextPosition(byCharacterOffset offset: Int)
    func setMarkedText(_ markedText: String, selectedRange: NSRange)
    func unmarkText()
    func insertText(_ text: String)
    func deleteBackward()
}

open class UIInputViewController {
    public init() {}

    open var textDocumentProxy: any UITextDocumentProxy { fatalError("テストではproxyOverrideを使う") }
    open var hasFullAccess: Bool { false }
    open func advanceToNextInputMode() {}
    open func dismissKeyboard() {}
}

/// Knows no real words: every word can go on with two endings, and none is misspelled
public final class UITextChecker {
    public init() {}

    public func completions(forPartialWordRange range: NSRange, in string: String, language: String) -> [String]? {
        ["\(string)er", "\(string)ing"]
    }

    public func rangeOfMisspelledWord(in string: String, range: NSRange, startingAt offset: Int, wrap: Bool, language: String) -> NSRange {
        NSRange(location: NSNotFound, length: 0)
    }

    public func guesses(forWordRange range: NSRange, in string: String, language: String) -> [String]? { nil }
}

public final class UIPasteboard {
    public static let general = UIPasteboard()

    public var string: String?
    public var hasStrings: Bool { string != nil }
}

public final class UIDevice {
    public static let current = UIDevice()

    public var identifierForVendor: UUID? { nil }
}

public final class UIImage {
    public init?(contentsOfFile path: String) { return nil }
}
