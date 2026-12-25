import Cocoa
import Composition
import InputMethodKit

/// Connects a text field of an application with a Composer. InputMethodKit makes one for each
@objc(KanariaInputController)
final class InputController: IMKInputController {
    /// The input modes in Info.plist
    private enum Mode: String {
        case hiragana = "tech.web-apps.inputmethod.Kanaria.Japanese"
        case roman = "tech.web-apps.inputmethod.Kanaria.Roman"
    }

    /// As much of the document as the converter looks at
    private static let contextLength = 100
    private static let nowhere = NSRange(location: NSNotFound, length: NSNotFound)

    private let services = InputServices.shared
    private lazy var composer = Composer(converter: services.converter, settings: services.preferences.composition)
    private var mode = Mode.hiragana

    // MARK: - Keys

    override func recognizedEvents(_ sender: Any!) -> Int { Int(NSEvent.EventTypeMask.keyDown.rawValue) }

    // The event can be nil: the emoji picker sends such
    override func handle(_ event: NSEvent?, client sender: Any!) -> Bool {
        guard let event, event.type == .keyDown, let client = sender as? any IMKTextInput else { return false }
        let key = KeyMap.key(for: event)
        // The system switches with these too, but not on every keyboard
        if key == .eisu {
            apply(composer.commit(), to: client)
            client.selectMode(Mode.roman.rawValue)
            return true
        }
        if key == .kana, !composer.isComposing {
            if mode == .roman { client.selectMode(Mode.hiragana.rawValue) }
            // Also when the system has switched already: an application would take the key for a control character
            return true
        }
        guard mode == .hiragana else { return false }

        let isComposing = composer.isComposing
        if !event.modifierFlags.isDisjoint(with: [.command, .option]) {
            // A shortcut, or a special character. It works on the document, so what is typed goes there first
            if isComposing { apply(composer.commit(), to: client) }
            return false
        }
        // While nothing is being typed, control keys are the application's
        if event.modifierFlags.contains(.control), !isComposing { return false }

        let result: Composer.Result
        if let key = KeyMap.resizingKey(for: event) {
            result = composer.handle(key, shift: true)
        } else if let key {
            result = composer.handle(key, shift: event.modifierFlags.contains(.shift)) { Self.precedingText(in: client) }
        } else {
            // The application does not expect other keys in the middle of typing
            return isComposing
        }
        apply(result, to: client)
        return result.isHandled
    }

    private static func precedingText(in client: any IMKTextInput) -> String {
        let selection = client.selectedRange()
        guard selection.location != NSNotFound, selection.location > 0 else { return "" }
        let length = min(selection.location, contextLength)
        return client.attributedSubstring(from: NSRange(location: selection.location - length, length: length))?.string ?? ""
    }

    // MARK: - Showing

    private func apply(_ result: Composer.Result, to client: any IMKTextInput) {
        guard result.isHandled else { return }
        if !result.committed.isEmpty { client.insertText(result.committed, replacementRange: Self.nowhere) }
        showMarkedText(in: client, committed: !result.committed.isEmpty)
        showCandidates(for: client)
    }

    private func showMarkedText(in client: any IMKTextInput, committed: Bool) {
        let marked = composer.marked
        // The text that went in has replaced the marked one
        if marked.isEmpty, committed { return }
        let text = NSMutableAttributedString()
        for (index, part) in marked.parts.enumerated() {
            let range = NSRange(location: 0, length: part.text.utf16.count)
            let style = part.style == .focusedPhrase ? kTSMHiliteSelectedConvertedText : part.style == .phrase ? kTSMHiliteConvertedText : kTSMHiliteRawText
            var attributes = mark(forStyle: style, at: range) as? [NSAttributedString.Key: Any] ?? [:]
            attributes[.markedClauseSegment] = index
            attributes[.underlineStyle] = (part.style == .focusedPhrase ? NSUnderlineStyle.thick : .single).rawValue
            text.append(NSAttributedString(string: part.text, attributes: attributes))
        }
        let cursor = marked.text.prefix(marked.cursor).utf16.count
        client.setMarkedText(text, selectionRange: NSRange(location: cursor, length: 0), replacementRange: Self.nowhere)
    }

    private func showCandidates(for client: any IMKTextInput) {
        guard let candidates = composer.candidates else {
            services.candidatePanel.hide(for: self)
            return
        }
        // Where the phrase begins on the screen
        var line = NSRect.zero
        let position = composer.marked.text.prefix(candidates.position).utf16.count
        _ = client.attributes(forCharacterIndex: position, lineHeightRectangle: &line)
        services.candidatePanel.show(candidates, below: line, level: Int(client.windowLevel()), for: self) { [weak self] index in
            guard let self, let client = self.client() else { return }
            self.apply(self.composer.chooseCandidate(at: index), to: client)
        }
    }

    // MARK: - The session

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        composer.settings = services.preferences.composition
        services.updateUserDictionary()
    }

    override func deactivateServer(_ sender: Any!) {
        commitComposition(sender)
        services.candidatePanel.hide(for: self)
        services.converter.saveLearning()
        super.deactivateServer(sender)
    }

    /// The application wants the typing to end, as when the user clicked elsewhere
    override func commitComposition(_ sender: Any!) {
        guard composer.isComposing else { return }
        guard let client = (sender as? any IMKTextInput) ?? client() else {
            composer.discard()
            return
        }
        apply(composer.commit(), to: client)
    }

    override func setValue(_ value: Any!, forTag tag: Int, client sender: Any!) {
        if tag == kTextServiceInputModePropertyTag, let value = value as? String, let mode = Mode(rawValue: value) {
            if mode != self.mode { commitComposition(sender) }
            self.mode = mode
        }
        super.setValue(value, forTag: tag, client: sender)
    }

    override func hidePalettes() {
        services.candidatePanel.hide(for: self)
        super.hidePalettes()
    }

    // MARK: - The input menu

    override func menu() -> NSMenu! {
        let menu = NSMenu()
        menu.addItem(withTitle: "設定…", action: #selector(showPreferences(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "単語を登録…", action: #selector(showWords(_:)), keyEquivalent: "")
        return menu
    }

    override func showPreferences(_ sender: Any!) {
        SettingsWindow.shared.show(.typing)
    }

    @objc private func showWords(_ sender: Any?) {
        SettingsWindow.shared.show(.words)
    }
}
