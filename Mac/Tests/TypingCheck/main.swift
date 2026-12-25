// Types into a text field with the installed input method, as a person would, and checks what comes out.
// The keys go through the system, so this needs the permission to control the computer (GitHub's runners have it).
// Usage: TypingCheck <folder for screenshots>, after TypingCheck --enable
import Carbon
import Cocoa

private let bundleID = "tech.web-apps.inputmethod.Kanaria"
private let screenshots = URL(filePath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")

private func fail(_ message: String) -> Never {
    print("FAILED: \(message)")
    exit(1)
}

// MARK: - The input source

private func inputSources() -> [(id: String, source: TISInputSource)] {
    let filter = [kTISPropertyBundleID as String: bundleID] as CFDictionary
    guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] else { return [] }
    return list.compactMap { source in
        guard let id = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return nil }
        return (Unmanaged<CFString>.fromOpaque(id).takeUnretainedValue() as String, source)
    }
}

private func currentInputSource() -> String {
    let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
    guard let id = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return "?" }
    return Unmanaged<CFString>.fromOpaque(id).takeUnretainedValue() as String
}

private func isTrue(_ property: CFString, of source: TISInputSource) -> Bool {
    guard let value = TISGetInputSourceProperty(source, property) else { return false }
    return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(value).takeUnretainedValue())
}

private func isEnabled() -> Bool {
    inputSources().contains { $0.id == bundleID + ".Japanese" && isTrue(kTISPropertyInputSourceIsEnabled, of: $0.source) }
}

private func enableInputMethod() {
    // The input method itself before its modes
    for (id, source) in inputSources().sorted(by: { $0.id.count < $1.id.count }) {
        print("enable \(id): \(TISEnableInputSource(source)), enabled: \(isTrue(kTISPropertyInputSourceIsEnabled, of: source))")
    }
}

private func selectInputMethod() -> Bool {
    guard let japanese = inputSources().first(where: { $0.id == bundleID + ".Japanese" }) else { fail("the input method is not registered") }
    print(
        "select: \(TISSelectInputSource(japanese.source)), enabled: \(isTrue(kTISPropertyInputSourceIsEnabled, of: japanese.source)),",
        "can be selected: \(isTrue(kTISPropertyInputSourceIsSelectCapable, of: japanese.source))")
    return currentInputSource() == bundleID + ".Japanese"
}

// Enabling shows only in processes started after it, so it is a step of its own
if CommandLine.arguments.contains("--enable") {
    enableInputMethod()
    exit(0)
}
if CommandLine.arguments.contains("--is-enabled") { exit(isEnabled() ? 0 : 1) }
if CommandLine.arguments.contains("--select") {
    let isSelected = selectInputMethod()
    // The parent has to be enabled too
    for (id, source) in inputSources() { print("\(id): enabled \(isTrue(kTISPropertyInputSourceIsEnabled, of: source))") }
    exit(isSelected ? 0 : 1)
}

// MARK: - Keys

private let letterKeys: [Character: Int] = [
    "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E, "f": kVK_ANSI_F, "g": kVK_ANSI_G,
    "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N,
    "o": kVK_ANSI_O, "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T, "u": kVK_ANSI_U,
    "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X, "y": kVK_ANSI_Y, "z": kVK_ANSI_Z, ".": kVK_ANSI_Period, " ": kVK_Space,
]

private func press(_ key: Int, flags: CGEventFlags = []) {
    for isDown in [true, false] {
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(key), keyDown: isDown) else { fail("cannot make a key event") }
        event.flags = flags
        event.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.03)
    }
}

private func type(_ text: String) {
    for character in text { press(letterKeys[character]!) }
}

// MARK: - The window

private let application = NSApplication.shared
application.setActivationPolicy(.regular)
private let window = NSWindow(contentRect: NSRect(x: 200, y: 300, width: 640, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
private let textView = NSTextView(frame: window.contentLayoutRect)
textView.font = .systemFont(ofSize: 24)
textView.isAutomaticSpellingCorrectionEnabled = false
textView.isAutomaticTextReplacementEnabled = false
window.title = "TypingCheck"
window.contentView = textView
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(textView)
application.activate(ignoringOtherApps: true)

private func onMain<T>(_ body: () -> T) -> T { DispatchQueue.main.sync(execute: body) }

private func screenshot(_ name: String) {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/sbin/screencapture")
    process.arguments = ["-x", screenshots.appending(path: name + ".png").path]
    try? process.run()
    process.waitUntilExit()
}

/// Waits, as the input method works in another process
private func expect(_ expected: String, marked: Bool = false, _ step: String) {
    var text = ""
    for _ in 0..<50 {
        text = onMain { textView.string }
        if text == expected, onMain({ textView.hasMarkedText() }) == marked {
            print("ok: \(step)")
            return
        }
        Thread.sleep(forTimeInterval: 0.1)
    }
    screenshot("failed")
    fail("\(step): \"\(text)\" instead of \"\(expected)\", with \(onMain { currentInputSource() })")
}

Thread.detachNewThread {
    Thread.sleep(forTimeInterval: 2)
    // A click makes it the active application, as nothing else surely does
    let middle = onMain { CGPoint(x: window.frame.midX, y: NSScreen.screens[0].frame.height - window.frame.midY) }
    for type in [CGEventType.leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: middle, mouseButton: .left)?.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.1)
    }
    Thread.sleep(forTimeInterval: 1)
    for _ in 0..<10 {
        if onMain({ selectInputMethod() }) { break }
        Thread.sleep(forTimeInterval: 1)
    }
    Thread.sleep(forTimeInterval: 2)
    print("now: \(onMain { currentInputSource() }), active: \(onMain { application.isActive })")

    type("kyouhaiitenkidesune.")
    expect("きょうはいいてんきですね。", marked: true, "kana")
    screenshot("1-typing")
    type(" ")
    expect("今日はいい天気ですね。", marked: true, "conversion")
    type(" ")
    Thread.sleep(forTimeInterval: 1)
    screenshot("2-candidates")
    press(kVK_UpArrow)
    expect("今日はいい天気ですね。", marked: true, "back to the first candidate")
    press(kVK_Return)
    expect("今日はいい天気ですね。", "commit")

    type("ariga")
    Thread.sleep(forTimeInterval: 1)
    screenshot("3-suggestions")
    press(kVK_Escape)
    expect("今日はいい天気ですね。", "escape")

    press(kVK_JIS_Eisu)
    Thread.sleep(forTimeInterval: 1)
    type("abc")
    expect("今日はいい天気ですね。abc", "letters")
    press(kVK_JIS_Kana)
    Thread.sleep(forTimeInterval: 1)
    type("sushi")
    press(kVK_F7)
    expect("今日はいい天気ですね。abcスシ", marked: true, "katakana")
    press(kVK_Return)
    expect("今日はいい天気ですね。abcスシ", "commit after letters")
    print("PASSED")
    exit(0)
}
application.run()
