import SwiftUI

/// An app for keyboard tests (not distributed).
/// It puts the same screen and logic as the keyboard extension in an ordinary app so tests can operate it
@main
struct KeyboardTestHostApp: App {
    init() {
        // Before building the screen (KeyboardState), restore settings changed by the previous test and apply the settings the UI test passed
        TestSettings.apply(ProcessInfo.processInfo.environment)
    }

    var body: some Scene {
        WindowGroup {
            HostView()
        }
    }
}

/// Settings passed from the UI test at launch (environment variables). Anything not passed returns to its default value
enum TestSettings {
    static func apply(_ environment: [String: String]) {
        let defaults = UserDefaults.standard
        // LAYOUT: flick / qwerty / romaji (with ROMAJI=1) (there is a mechanism that remembers the last layout used, so decide it every time)
        defaults.set(environment["LAYOUT"] ?? "flick", forKey: "keyboard.layout")
        // RECENT_EMOJI: recently used emoji (separated by |). Empty if absent
        let recents = environment["RECENT_EMOJI"].map { $0.split(separator: "|").map(String.init) } ?? []
        defaults.set(recents, forKey: "keyboard.recentEmoji")

        applySettings(environment)
        // THEME: the ID of a theme that comes with the app, as if bought (so is a font of KEY_FONT). THEME_PHOTO=1: with a made-up photo behind the keys
        applyTheme(environment)
        // The key that stops learning is placed with FUNCTION_KEY_LAYOUT
        defaults.removeObject(forKey: "keyboard.learningPaused")
        // ROMAJI=1: Japanese on QWERTY, as in Kanaria Dev
        RomajiSetting.isOn = environment["ROMAJI"] == "1"
        RomajiSetting.boardOrder = KeyboardBoard.allCases
        KeyboardState.makeLetterInput = RomajiLetterInput.makeIfOn
        KeyboardState.boardOrder = { RomajiSetting.boardOrder }
        // FLICK_DISTANCE_KEYS: per-key flick distances ("kana/あ=32|kana/か=8")
        KeyboardSettings.flickDistanceOverrides = Dictionary(
            (environment["FLICK_DISTANCE_KEYS"] ?? "").split(separator: "|").compactMap { pair in
                let parts = pair.split(separator: "=")
                guard parts.count == 2, let value = Double(parts[1]) else { return nil }
                return (String(parts[0]), value)
            },
            uniquingKeysWith: { $1 }
        )
        // DELETE_FLICK_DISTANCE: the delete key's line-delete distance (its per-key setting)
        KeyboardSettings.deleteFlickDistance =
            environment["DELETE_FLICK_DISTANCE"].flatMap(Double.init) ?? KeyboardSettings.defaultDeleteFlickDistance
        // SNIPPETS: snippets (separated by |, newlines written as ⏎, in a category: "category>text")
        let snippets = (environment["SNIPPETS"] ?? "").replacingOccurrences(of: "⏎", with: "\n").split(separator: "|").map { item -> Snippet in
            let parts = item.split(separator: ">", maxSplits: 1).map(String.init)
            return parts.count == 2 ? Snippet(text: parts[1], category: parts[0]) : Snippet(text: parts[0])
        }
        SnippetStore.save(snippets)
    }

    /// Every setting (KeyboardSettings.all) goes back to its standard value, unless the variable named after its key is there:
    /// WIDE_WIDTH=540 for wideWidth, KEY_STYLE=flat for keyStyle, 1 to turn one on, JSON for those with several values
    private static func applySettings(_ environment: [String: String]) {
        for setting in KeyboardSettings.all {
            setting.reset()
            let name = setting.key.reduce(into: "") { $0 += $1.isUppercase ? "_\($1)" : $1.uppercased() }
            guard let text = environment[name] else { continue }
            var values = [SettingValue.string(text), .bool(text == "1")]
            if let json = try? JSONDecoder().decode(SettingValue.self, from: Data(text.utf8)) { values.insert(json, at: 0) }
            guard let value = values.first(where: { setting.sanitized($0) != nil }) else {
                fatalError("\(name)=\(text) は使えない値")
            }
            setting.apply(value)
        }
    }

    private static func applyTheme(_ environment: [String: String]) {
        PaidFeatures.unlocked = environment["THEME"] == nil && environment["KEY_FONT"] == nil ? [] : Set(PaidFeature.allCases)
        KeyboardSettings.themeID = environment["THEME"]
        KeyboardSettings.customThemes = []
        guard environment["THEME_PHOTO"] == "1", var theme = KeyboardSettings.chosenTheme else { return }
        theme.id = "photo"
        theme.keyOpacity = 0.7
        // The test host has no App Group: a folder of its own
        ThemePhotoStore.folderOverride = FileManager.default.temporaryDirectory.appendingPathComponent("ThemePhotos")
        theme.photo = try? ThemePhotoStore.save(photo().jpegData(compressionQuality: 0.9)!)
        KeyboardSettings.customThemes = [theme]
        KeyboardSettings.themeID = theme.id
    }

    /// A made-up photo to put behind the keys
    static func photo() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { context in
            let colors = [UIColor.systemTeal.cgColor, UIColor.systemIndigo.cgColor, UIColor.systemOrange.cgColor]
            let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil)!
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 800, y: 600), options: [])
            UIColor.white.setFill()
            for x in stride(from: 40, to: 800, by: 160) {
                context.cgContext.fillEllipse(in: CGRect(x: x, y: 80 + x / 3, width: 90, height: 90))
            }
        }
    }
}

/// The UI test's "reset" returns to the same state as a relaunch (faster than relaunching).
/// It rebuilds the keyboard state and the text field, and applies the launch settings again
struct HostView: View {
    @State private var session = 0

    var body: some View {
        HostContent {
            TestSettings.apply(ProcessInfo.processInfo.environment)
            session += 1
        }
        .id(session)
    }
}

struct HostContent: View {
    let reset: () -> Void
    @StateObject private var state = KeyboardState()
    @StateObject private var proxy = FakeTextProxy()

    /// HOST_WIDTH: the width in which to place the keyboard (to try a wide screen such as the inner screen of the iPhone Duo).
    /// If wider than the screen, it is shrunk to fit
    private let hostWidth = ProcessInfo.processInfo.environment["HOST_WIDTH"].flatMap(Double.init).map { CGFloat($0) }

    /// The width the screen leaves for the content. Not the screen's own width: on the iPhone Duo the safe area takes a
    /// strip at the side, and a keyboard as wide as the screen would stick out of it
    @State private var availableWidth: CGFloat = 0

    /// SCREENSHOT=1: a plain note screen for the App Store screenshots (Tests/Screenshots). In the simulator, the
    /// real keyboard's candidate bar comes out blurred, so the keyboard screens are taken here
    private let isScreenshot = ProcessInfo.processInfo.environment["SCREENSHOT"] == "1"

    var body: some View {
        if isScreenshot {
            screenshotBody
        } else {
            testBody
        }
    }

    private var screenshotBody: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                Text("メモ").font(.largeTitle.bold())
                (Text(proxy.before) + Text(proxy.marked).underline() + Text("|").foregroundColor(.accentColor) + Text(proxy.after))
                    .font(.title3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            Spacer()
            keyboard
                .padding(.bottom, 8)
                .background(Color(uiColor: .systemGray5).ignoresSafeArea(edges: .bottom))
        }
        .onAppear(perform: setUp)
    }

    private var testBody: some View {
        VStack(spacing: 8) {
            // Show committed text and composing text separately so tests can read them
            // Show newlines as ⏎ and the cursor as | so tests can read newlines and the cursor position
            Text("C:\((proxy.before + "|" + proxy.after).replacingOccurrences(of: "\n", with: "⏎"))")
                .accessibilityIdentifier("committed")
            Text("M:\(proxy.marked)")
                .accessibilityIdentifier("marked")
            HStack {
                Button("リセット") {
                    state.commitAsIs()
                    reset()
                }
                .accessibilityIdentifier("reset")
                // Imitates when the app empties the text field after sending without committing, such as in LINE
                Button("送信して空にする") {
                    proxy.clearByHostApp()
                    state.handleExternalTextChange()
                }
                .accessibilityIdentifier("host-clear")
            }
            Spacer()
            keyboard
                // The area where the keyboard is placed. In wide-screen tests, key positions are measured from this area
                .background(
                    Rectangle()
                        .fill(Color(uiColor: .secondarySystemBackground))
                        .accessibilityElement()
                        .accessibilityLabel("キーボードの範囲")
                        .accessibilityIdentifier("keyboard-area")
                )
        }
        .onAppear(perform: setUp)
    }

    private func setUp() {
        do {
            state.proxyOverride = proxy
            // Let the UI test pass the initial text and the clipboard contents
            let environment = ProcessInfo.processInfo.environment
            proxy.reset(before: environment["TEXT_BEFORE"] ?? "", after: environment["TEXT_AFTER"] ?? "")
            if let clipboard = environment["CLIPBOARD"] {
                UIPasteboard.general.string = clipboard
                state.hasFullAccessOverride = true
            }
            state.reloadSettings()
            if let hostWidth { state.setRoom(width: hostWidth, isShort: false) }
            // SYNTAX=markdown: the text field asks for the row of syntax keys
            state.prepareSyntax(for: environment["SYNTAX"])
            // SNIPPET_MENU="x,y x,y": open the snippet list from a globe key in the bottom left and move the finger over these
            // points (for a screenshot, which cannot be taken while a UI test holds a finger down)
            if let points = environment["SNIPPET_MENU"] {
                let menu = state.snippetMenu
                menu.show(key: CGRect(x: 4, y: state.keyboardHeight - 54, width: 60, height: 50), minX: 0, maxX: UIScreen.main.bounds.width)
                for point in points.split(separator: " ") {
                    let values = point.split(separator: ",").compactMap { Double($0) }
                    menu.hover(at: CGPoint(x: values[0], y: values[1]))
                }
            }
        }
    }

    @ViewBuilder private var keyboard: some View {
        if let hostWidth {
            let scale = availableWidth > 0 ? min(1, availableWidth / hostWidth) : 1
            VStack(spacing: 0) {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 0)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { availableWidth = $0 }
                KeyboardView(state: state)
                    .frame(width: hostWidth, height: state.keyboardHeight)
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: hostWidth * scale, height: state.keyboardHeight * scale, alignment: .topLeading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            KeyboardView(state: state)
                .frame(height: state.keyboardHeight)
        }
    }
}
