import Conversion
import UIKit
import XCTest
@testable import KeyboardTestHost

/// Takes pictures of the keyboard, for a PR to show which of them it changed (.github/scripts/compare-pictures.py).
/// Nothing is judged here: this only fails when the keyboard cannot be drawn.
///
/// PICTURES_FOLDER (for xcodebuild, TEST_RUNNER_PICTURES_FOLDER) is where they go. Without it, they are not taken
final class KeyboardPictureTests: HostedKeyboardTestCase {
    private struct Screen {
        /// Tells which picture to compare with which: a new name makes it a new picture
        let name: String
        var layout = KeyboardState.Layout.flick
        var width: CGFloat = 390
        var isShort = false
        var isDark = false
        var settings: [String: SettingValue] = [:]
        var prepare: (KeyboardPictureTests) -> Void = { _ in }
    }

    private static let styles: [(name: String, value: KeyboardSettings.KeyStyle)] = [("標準", .standard), ("フラット", .flat), ("輪郭線", .outline)]

    private static let pages: [(name: String, layout: KeyboardState.Layout, open: (KeyboardState) -> Void)] = [
        ("フリック かな", .flick, { _ in }),
        ("フリック 英字", .flick, { $0.switchTab() }),
        ("フリック 数字", .flick, { $0.switchTab(); $0.switchTab() }),
        ("QWERTY 英字", .qwerty, { _ in }),
        ("QWERTY 数字", .qwerty, { $0.switchTab() }),
        ("QWERTY 記号", .qwerty, { $0.switchTab(); $0.toggleSymbolPage() }),
    ]

    /// The other looks only for the first page of each layout, to save time (each picture takes about half a second)
    private static let looks: [Screen] = pages.enumerated().flatMap { index, page in
        styles.prefix(index % 3 == 0 ? styles.count : 1).flatMap { style in
            [false, true].map { isDark in
                Screen(
                    name: "\(page.name)、\(style.name)、\(isDark ? "ダーク" : "ライト")", layout: page.layout, isDark: isDark,
                    settings: ["keyStyle": .string(style.value.rawValue)], prepare: { page.open($0.state) }
                )
            }
        }
    }

    private static let themes: [Screen] = KeyboardTheme.presets.map { theme in
        Screen(name: "着せ替え \(theme.name)", settings: ["themeID": .string(theme.id)])
    } + [
        Screen(name: "着せ替え 桜、ダーク", isDark: true, settings: ["themeID": .string("sakura")]),
        Screen(name: "着せ替え 写真", settings: ["themeID": .string("photo")]),
    ]

    private static let fonts: [Screen] = KeyFont.all.filter { $0 != .standard }.map { font in
        Screen(name: "フォント \(font.title)", settings: ["keyFont": .string(font.id)], prepare: { $0.type("かんじ") })
    }

    private static let widths: [Screen] = [
        Screen(name: "幅 375 フリック", width: 375),
        Screen(name: "幅 375 QWERTY", layout: .qwerty, width: 375),
        Screen(name: "外側の画面 フリック", width: 466),
        Screen(name: "外側の画面 左寄せ", width: 466, settings: ["outerAlignment": .string("leading")]),
        Screen(name: "広い画面 フリック", width: 790),
        Screen(name: "広い画面 フリック 両側", width: 790, settings: ["wideAlignment": .string("both")]),
        Screen(name: "広い画面 フリック 候補を右に", width: 790, settings: ["wideAlignment": .string("candidatesRight")], prepare: { $0.type("かんじ") }),
        Screen(
            name: "広い画面 フリック 候補を右に、フォント 明朝", width: 790,
            settings: ["wideAlignment": .string("candidatesRight"), "keyFont": .string("mincho")], prepare: { $0.type("かんじ") }
        ),
        Screen(
            name: "広い画面 フリック 候補を左に、同じ幅、ダーク", width: 790, isDark: true,
            settings: ["wideAlignment": .string("candidatesLeft"), "candidatesMatchKeyWidth": .bool(true)],
            prepare: { $0.type("かんじ"); $0.state.space() }
        ),
        Screen(name: "広い画面 QWERTY", layout: .qwerty, width: 790),
        Screen(name: "広い画面 QWERTY 両側", layout: .qwerty, width: 790, settings: ["qwertyWideAlignment": .string("both")]),
        Screen(name: "横向き フリック", width: 844, isShort: true),
        Screen(name: "横向き QWERTY", layout: .qwerty, width: 844, isShort: true),
    ]

    private static let others: [Screen] = [
        Screen(name: "高さ 90%", settings: ["keyHeightPercent": .number(90)]),
        Screen(name: "高さ 120%", settings: ["keyHeightPercent": .number(120)]),
        Screen(name: "数字の段", layout: .qwerty, settings: ["qwertyNumberRow": .bool(true)]),
        Screen(name: "フリックの記号の薄い表示", settings: ["flickSymbolHints": .bool(true)]),
        Screen(name: "機能キーの入れ替え", settings: ["functionKeyLayout": SettingSamples.withLearningKey]),
        Screen(name: "大文字", layout: .qwerty, prepare: { $0.state.toggleShift() }),
        Screen(name: "記法キー", prepare: { $0.state.prepareSyntax(for: "markdown") }),
        Screen(name: "貼り付けとつまみ", prepare: {
            UIPasteboard.general.string = "コピーした文字"
            $0.state.hasFullAccessOverride = true
            $0.state.refreshClipboard()
        }),
        Screen(name: "つまみを動かしているとき", prepare: {
            guard let handle = $0.cursorHandle else { return XCTFail("つまみがない") }
            handle.press(at: CGPoint(x: 52, y: 18))
            handle.drag(to: CGPoint(x: 36, y: 18))
        }),
        Screen(name: "つまみなし", settings: ["cursorHandlePlace": .string("none")]),
        Screen(name: "つまみの段", settings: ["cursorHandlePlace": .string("row")]),
        Screen(name: "つまみの段、変換候補、ダーク", isDark: true, settings: ["cursorHandlePlace": .string("row")], prepare: { $0.type("かんじ") }),
        Screen(name: "つまみの段、QWERTY、輪郭線", layout: .qwerty, settings: ["cursorHandlePlace": .string("row"), "keyStyle": .string("outline")]),
        Screen(name: "つまみの段、目盛り", settings: ["cursorHandlePlace": .string("row"), "cursorRowLook": .string("scale")]),
        Screen(name: "つまみの段、点", settings: ["cursorHandlePlace": .string("row"), "cursorRowLook": .string("dots")]),
        Screen(name: "つまみの段、動かしているとき", settings: ["cursorHandlePlace": .string("row")], prepare: { $0.dragCursorRow() }),
        Screen(name: "つまみの段、目盛り、動かしているとき", isDark: true, settings: [
            "cursorHandlePlace": .string("row"), "cursorRowLook": .string("scale"),
        ], prepare: { $0.dragCursorRow() }),
        Screen(name: "つまみの段、点、動かしているとき", isDark: true, settings: [
            "cursorHandlePlace": .string("row"), "cursorRowLook": .string("dots"),
        ], prepare: { $0.dragCursorRow() }),
        Screen(name: "つまみの段、広い画面 候補を右に", width: 790, settings: [
            "cursorHandlePlace": .string("row"), "wideAlignment": .string("candidatesRight"),
        ], prepare: { $0.type("かんじ") }),
        Screen(name: "変換候補", prepare: { $0.type("かんじ") }),
        Screen(name: "変換候補、ダーク", isDark: true, prepare: { $0.type("かんじ") }),
        Screen(name: "絵文字", prepare: { $0.state.openEmoji() }),
        Screen(name: "絵文字、ダーク", isDark: true, prepare: { $0.state.openEmoji() }),
    ]

    func testTakePictures() async throws {
        guard let path = ProcessInfo.processInfo.environment["PICTURES_FOLDER"], !path.isEmpty else {
            throw XCTSkip("画像を置く場所がない（PICTURES_FOLDER）")
        }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        ThemePhotoStore.folderOverride = FileManager.default.temporaryDirectory.appendingPathComponent("PictureThemePhotos")
        defer { ThemePhotoStore.folderOverride = nil }
        engine.words = ["漢字", "感じ", "幹事", "監事", "かんじ", "カンジ", "完治", "莞爾"]

        let start = Date()
        let screens = Self.looks + Self.themes + Self.fonts + Self.widths + Self.others
        XCTAssertEqual(Set(screens.map(\.name)).count, screens.count, "同じ名前の画像がある")
        var pictures: [Index.Picture] = []
        for screen in screens {
            let picture = try await take(screen)
            let file = "\(pictures.count).png"
            try XCTUnwrap(picture.pngData()).write(to: folder.appendingPathComponent(file))
            pictures.append(.init(name: screen.name, file: file))
        }
        let index = Index(system: UIDevice.current.systemVersion, pictures: pictures)
        try JSONEncoder().encode(index).write(to: folder.appendingPathComponent("index.json"))
        print("キーボードの画像: \(pictures.count)枚、\(Int(Date().timeIntervalSince(start)))秒")
    }

    /// index.json
    private struct Index: Encodable {
        struct Picture: Encodable {
            let name: String
            let file: String
        }

        /// The iOS that drew them: another one draws everything a little differently
        let system: String
        let pictures: [Picture]
    }

    private func dragCursorRow() {
        guard let handle = cursorHandle else { return XCTFail("つまみがない") }
        handle.press(at: CGPoint(x: 200, y: 9))
        handle.drag(to: CGPoint(x: 166, y: 9))
    }

    private func take(_ screen: Screen) async throws -> UIImage {
        KeyboardSettings.all.forEach { $0.reset() }
        KeyboardSettings.conversionEngine = mock.id
        if screen.settings["themeID"] == .string("photo") {
            KeyboardSettings.customThemes = [try photoTheme()]
        }
        for (key, value) in screen.settings {
            let setting = try XCTUnwrap(KeyboardSettings.all.first { $0.key == key }, key)
            setting.apply(value)
            XCTAssertNotNil(setting.sanitized(value), "\(screen.name): \(key)に使えない値")
        }
        open(layout: screen.layout)
        state.reloadSettings()
        try await show(width: screen.width, isShort: screen.isShort, style: screen.isDark ? .dark : .light)
        defer { close() }
        // About the gray iOS draws behind the keys
        window?.rootViewController?.view.backgroundColor = screen.isDark ? UIColor(white: 0.17, alpha: 1) : UIColor(red: 0.82, green: 0.83, blue: 0.86, alpha: 1)
        screen.prepare(self)
        window?.frame.size.height = state.keyboardHeight
        return try await stillImage()
    }

    private func photoTheme() throws -> KeyboardTheme {
        var theme = try XCTUnwrap(KeyboardTheme.presets.first { $0.id == "sakura" })
        theme.id = "photo"
        theme.keyOpacity = 0.7
        theme.photo = try ThemePhotoStore.save(try XCTUnwrap(TestSettings.photo().jpegData(compressionQuality: 0.9)))
        return theme
    }

    /// The keys are already in place (show). Wait for what `prepare` changed, without drawing twice: drawing takes the most time
    private func stillImage() async throws -> UIImage {
        try await Task.sleep(for: .milliseconds(100))
        window?.layoutIfNeeded()
        return try image(scale: 2)
    }
}
