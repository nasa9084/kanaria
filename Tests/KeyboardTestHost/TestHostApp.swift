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
        // LAYOUT: flick / qwerty (there is a mechanism that remembers the last layout used, so decide it every time)
        defaults.set(environment["LAYOUT"] ?? "flick", forKey: "keyboard.layout")
        // RECENT_EMOJI: recently used emoji (separated by |). Empty if absent
        let recents = environment["RECENT_EMOJI"].map { $0.split(separator: "|").map(String.init) } ?? []
        defaults.set(recents, forKey: "keyboard.recentEmoji")

        KeyboardSettings.accentColor = environment["ACCENT"] ?? KeyboardSettings.defaultAccentColor
        // KEY_STYLE: standard / flat / outline (how the keys look)
        KeyboardSettings.keyStyle = environment["KEY_STYLE"].flatMap(KeyboardSettings.KeyStyle.init(rawValue:)) ?? .standard
        // KEY_FONT: the ID of a font for the keys, as if bought. KEY_FONT_CANDIDATES=0: not for the candidates
        KeyboardSettings.chosenKeyFont = environment["KEY_FONT"].flatMap(KeyFont.init(id:)) ?? .standard
        KeyboardSettings.keyFontOnCandidates = environment["KEY_FONT_CANDIDATES"] != "0"
        // THEME: the ID of a theme that comes with the app, as if bought. THEME_PHOTO=1: with a made-up photo behind the keys
        applyTheme(environment)
        KeyboardSettings.wideAlignment = environment["WIDE_ALIGNMENT"].flatMap(KeyboardSettings.WideAlignment.init(rawValue:)) ?? .center
        // QWERTY_WIDE_ALIGNMENT: the QWERTY keyboard's position. Follows WIDE_ALIGNMENT if absent
        KeyboardSettings.qwertyWideAlignmentIfSet = environment["QWERTY_WIDE_ALIGNMENT"].flatMap(KeyboardSettings.WideAlignment.init(rawValue:))
        // WIDE_WIDTH, SIDE_GAP: the width when narrowed there, and the space between the two sides.
        // QWERTY_WIDE_WIDTH, QWERTY_SIDE_GAP: the QWERTY keyboard's. Follow the ones above if absent
        KeyboardSettings.wideWidth = environment["WIDE_WIDTH"].flatMap(Double.init) ?? KeyboardSettings.defaultWideWidth
        KeyboardSettings.qwertyWideWidthIfSet = environment["QWERTY_WIDE_WIDTH"].flatMap(Double.init)
        KeyboardSettings.sideGap = environment["SIDE_GAP"].flatMap(Double.init) ?? KeyboardSettings.defaultSideGap
        KeyboardSettings.qwertySideGapIfSet = environment["QWERTY_SIDE_GAP"].flatMap(Double.init)
        // OUTER_ALIGNMENT, OUTER_WIDTH: the position and width on the iPhone Duo's outer screen.
        // QWERTY_OUTER_ALIGNMENT, QWERTY_OUTER_WIDTH: the QWERTY keyboard's. Follow the ones above if absent
        KeyboardSettings.outerAlignment = KeyboardSettings.outerAlignment(from: environment["OUTER_ALIGNMENT"]) ?? .stretch
        KeyboardSettings.qwertyOuterAlignmentIfSet = KeyboardSettings.outerAlignment(from: environment["QWERTY_OUTER_ALIGNMENT"])
        KeyboardSettings.outerWidth = environment["OUTER_WIDTH"].flatMap(Double.init) ?? KeyboardSettings.defaultOuterWidth
        KeyboardSettings.qwertyOuterWidthIfSet = environment["QWERTY_OUTER_WIDTH"].flatMap(Double.init)
        // QWERTY_NUMBER_ROW=1: a row of digits above the QWERTY letters
        KeyboardSettings.qwertyNumberRow = environment["QWERTY_NUMBER_ROW"] == "1"
        // QWERTY_NUMBER_ROW_WIDE_ONLY=1: that row only on wide screens
        KeyboardSettings.qwertyNumberRowWideOnly = environment["QWERTY_NUMBER_ROW_WIDE_ONLY"] == "1"
        // KEY_HEIGHT: the height of the keys in percent. LAYOUTS: both / flick / qwerty
        KeyboardSettings.keyHeightPercent = environment["KEY_HEIGHT"].flatMap(Double.init) ?? KeyboardSettings.defaultKeyHeightPercent
        KeyboardSettings.layouts = environment["LAYOUTS"].flatMap(KeyboardSettings.Layouts.init(rawValue:)) ?? .both
        // The key that stops learning is placed with FUNCTION_KEYS
        defaults.removeObject(forKey: "keyboard.learningPaused")
        // QWERTY_FLICK_DIGITS=1: digits by flicking down the QWERTY top row
        KeyboardSettings.qwertyFlickDigits = environment["QWERTY_FLICK_DIGITS"] == "1"
        // QWERTY_FLICK_UPPERCASE=1: uppercase by flicking QWERTY letters up
        KeyboardSettings.qwertyFlickUppercase = environment["QWERTY_FLICK_UPPERCASE"] == "1"
        // ROMAJI=1: Japanese on QWERTY, as in Kanaria Dev
        RomajiSetting.isOn = environment["ROMAJI"] == "1"
        KeyboardState.makeLetterInput = RomajiLetterInput.makeIfOn
        // SYMBOL_LAYOUT: the changed keys of the numbers/symbols pages (SymbolLayout.changes as JSON)
        let symbolChanges = environment["SYMBOL_LAYOUT"].flatMap {
            try? JSONDecoder().decode([String: [String]].self, from: Data($0.utf8))
        }
        KeyboardSettings.symbolLayout = SymbolLayout(changes: symbolChanges ?? [:])
        // FLICK_SYMBOLS: the changed symbols of the flick keyboard and the QWERTY letter keys (FlickSymbols.changes as JSON).
        // FLICK_SYMBOL_HINTS=1: show the symbols small on the keys
        let flickChanges = environment["FLICK_SYMBOLS"].flatMap {
            try? JSONDecoder().decode([String: String].self, from: Data($0.utf8))
        }
        KeyboardSettings.flickSymbols = FlickSymbols(changes: flickChanges ?? [:])
        KeyboardSettings.flickSymbolHints = environment["FLICK_SYMBOL_HINTS"] == "1"
        // FUNCTION_KEYS: the places of the function keys (FunctionKeyLayout.changes as JSON)
        let functionKeyChanges = environment["FUNCTION_KEYS"].flatMap {
            try? JSONDecoder().decode([String: [String]].self, from: Data($0.utf8))
        }
        KeyboardSettings.functionKeyLayout = FunctionKeyLayout(changes: functionKeyChanges ?? [:])
        // FLICK_DISTANCE: the flick distance of all character keys. FLICK_DISTANCE_KEYS: per-key distances ("kana/あ=32|kana/か=8")
        KeyboardSettings.flickDistance =
            environment["FLICK_DISTANCE"].flatMap(Double.init) ?? FlickSensitivity.defaultDistance
        KeyboardSettings.flickDistanceOverrides = Dictionary(
            (environment["FLICK_DISTANCE_KEYS"] ?? "").split(separator: "|").compactMap { pair in
                let parts = pair.split(separator: "=")
                guard parts.count == 2, let value = Double(parts[1]) else { return nil }
                return (String(parts[0]), value)
            },
            uniquingKeysWith: { $1 }
        )
        // QUICK_TAP_TIME: the time (ms) within which letting go counts as a tap (0 or absent: off)
        KeyboardSettings.quickTapTime = environment["QUICK_TAP_TIME"].flatMap(Double.init) ?? QuickTap.defaultTime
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

    private static func applyTheme(_ environment: [String: String]) {
        PaidFeatures.unlocked = environment["THEME"] == nil && environment["KEY_FONT"] == nil ? [] : Set(PaidFeature.allCases)
        KeyboardSettings.themeID = environment["THEME"]
        KeyboardSettings.customThemes = []
        guard environment["THEME_PHOTO"] == "1", var theme = KeyboardSettings.chosenTheme else { return }
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { context in
            let colors = [UIColor.systemTeal.cgColor, UIColor.systemIndigo.cgColor, UIColor.systemOrange.cgColor]
            let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil)!
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 800, y: 600), options: [])
            UIColor.white.setFill()
            for x in stride(from: 40, to: 800, by: 160) {
                context.cgContext.fillEllipse(in: CGRect(x: x, y: 80 + x / 3, width: 90, height: 90))
            }
        }
        theme.id = "photo"
        theme.keyOpacity = 0.7
        // The test host has no App Group: a folder of its own
        ThemePhotoStore.folderOverride = FileManager.default.temporaryDirectory.appendingPathComponent("ThemePhotos")
        theme.photo = try? ThemePhotoStore.save(photo.jpegData(compressionQuality: 0.9)!)
        KeyboardSettings.customThemes = [theme]
        KeyboardSettings.themeID = theme.id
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
