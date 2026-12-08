import XCTest
@testable import AppTestHost

/// Settings saved by the app and read by the keyboard extension
final class SharedKeyboardSettingsTests: XCTestCase {
    override func tearDown() {
        KeyboardSettings.accentColor = KeyboardSettings.defaultAccentColor
        KeyboardSettings.wideAlignment = .center
        KeyboardSettings.deleteFlickDistance = KeyboardSettings.defaultDeleteFlickDistance
        SnippetStore.save([])
        KeyboardLog.clear()
    }

    func testSettingsAreStoredInAppGroupWithPrefix() {
        KeyboardSettings.accentColor = "FF9500"
        KeyboardSettings.wideAlignment = .leading
        KeyboardSettings.deleteFlickDistance = 48
        let defaults = AppGroup.defaults
        XCTAssertEqual(defaults.string(forKey: "keyboard.accentColor"), "FF9500")
        XCTAssertEqual(defaults.string(forKey: "keyboard.wideAlignment"), "leading")
        XCTAssertEqual(defaults.double(forKey: "keyboard.deleteFlickDistance"), 48)
    }

    func testFlickDistanceDefaultsAndPerKeyOverrides() {
        defer {
            KeyboardSettings.flickDistance = FlickSensitivity.defaultDistance
            KeyboardSettings.flickDistanceOverrides = [:]
        }
        AppGroup.defaults.removeObject(forKey: "keyboard.flickDistance")
        XCTAssertEqual(KeyboardSettings.flickDistance, FlickSensitivity.defaultDistance)
        // Out of range values stored by some other means are ignored
        AppGroup.defaults.set(1000.0, forKey: "keyboard.flickDistance")
        XCTAssertEqual(KeyboardSettings.flickDistance, FlickSensitivity.defaultDistance)
        // Saved values are rounded to the slider's step and kept in range
        KeyboardSettings.flickDistance = 21
        XCTAssertEqual(AppGroup.defaults.double(forKey: "keyboard.flickDistance"), 22)
        KeyboardSettings.flickDistance = 2
        XCTAssertEqual(KeyboardSettings.flickDistance, FlickSensitivity.range.lowerBound)

        KeyboardSettings.flickDistance = 20
        KeyboardSettings.flickDistanceOverrides = ["kana/あ": 30, "nothing/x": 12]
        XCTAssertEqual(KeyboardSettings.flickDistanceOverrides, ["kana/あ": 30], "知らないキーは保存しない")
        XCTAssertEqual(KeyboardSettings.flickDistance(for: "kana/あ"), 30)
        XCTAssertEqual(KeyboardSettings.flickDistance(for: "kana/か"), 20)
        XCTAssertEqual(KeyboardSettings.flickDistance(for: nil), 20)
        KeyboardSettings.flickDistanceOverrides = [:]
        XCTAssertNil(AppGroup.defaults.object(forKey: "keyboard.flickDistanceOverrides"))
    }

    func testFlickKeyIDs() {
        XCTAssertEqual(FlickSensitivity.keyID(page: .english, center: "A"), "english/a", "シフト中も同じキー")
        // Every page has keys, and IDs do not collide across pages
        for page in FlickSensitivity.Page.allCases {
            let ids = FlickSensitivity.rows(of: page).joined().compactMap(\.id)
            XCTAssertFalse(ids.isEmpty, "\(page)")
            XCTAssertEqual(Set(ids).count, ids.count, "\(page)")
        }
        XCTAssertTrue(FlickSensitivity.allKeyIDs.contains("kana/や"))
        XCTAssertTrue(FlickSensitivity.allKeyIDs.contains("number/."))
        XCTAssertTrue(FlickSensitivity.allKeyIDs.contains("qwerty/."))
        XCTAssertEqual(FlickSensitivity.rows(of: .kana).count, 4)
        XCTAssertEqual(FlickSensitivity.rows(of: .kana).joined().count, 12)
    }

    func testUnknownStoredAlignmentFallsBackToCenter() {
        AppGroup.defaults.set("diagonal", forKey: "keyboard.wideAlignment")
        XCTAssertEqual(KeyboardSettings.wideAlignment, .center)
    }

    func testChoicesContainDefaults() {
        XCTAssertTrue(KeyboardSettings.accentColorChoices.contains { $0.hex == KeyboardSettings.defaultAccentColor })
        XCTAssertTrue(KeyboardSettings.deleteFlickDistanceChoices.contains { $0.distance == KeyboardSettings.defaultDeleteFlickDistance })
    }

    func testAppGroupIDIsDerivedFromBundleID() {
        XCTAssertEqual(AppGroup.id, "group." + (Bundle.main.bundleIdentifier ?? ""))
    }

    func testSnippetsBrokenDataLoadsAsEmpty() {
        AppGroup.defaults.set(Data("broken".utf8), forKey: "keyboard.snippets")
        XCTAssertEqual(SnippetStore.load(), [])
    }

    /// The keyboard log (a file in the App Group). The app's "Keyboard log" screen reads this
    func testKeyboardLogWritesAndClears() throws {
        try XCTSkipIf(
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) == nil,
            "App Group の場所が使えない（テスト用アプリの entitlements が効いていない）"
        )
        KeyboardLog.clear()
        KeyboardLog.add("1行目")
        KeyboardLog.add("2行目")
        KeyboardLog.flush()
        let lines = KeyboardLog.load().map(\.line)
        XCTAssertEqual(lines.count, 2)
        // Newest first. The time and memory usage are added at the front
        XCTAssertTrue(lines[0].hasSuffix(" 2行目"), lines[0])
        XCTAssertTrue(lines[1].contains("MB] 1行目"), lines[1])
        XCTAssertTrue(KeyboardLog.text().contains("1行目"))
        KeyboardLog.clear()
        XCTAssertTrue(KeyboardLog.load().isEmpty)
    }
}

/// The list behind the "オープンソースライセンス" screen
final class OpenSourceLicensesTests: XCTestCase {
    func testEveryComponentHasALicenseText() {
        XCTAssertFalse(OpenSourceLicenses.components.isEmpty)
        for component in OpenSourceLicenses.components {
            XCTAssertFalse(component.licenseText.isEmpty, component.name)
            XCTAssertNotNil(URL(string: component.url), component.name)
        }
        XCTAssertEqual(Set(OpenSourceLicenses.components.map(\.id)).count, OpenSourceLicenses.components.count, "名前が重なっている")
    }

    func testIncludesWhatTheAppShips() {
        let names = OpenSourceLicenses.components.map(\.name).joined(separator: "\n")
        for name in ["AzooKeyKanaKanjiConverter", "llama.cpp", "zenz-v3-small", "marisa-trie", "Swift Collections"] {
            XCTAssertTrue(names.contains(name), name)
        }
    }
}

final class KeyboardInstallationTests: XCTestCase {
    func testAddedWhenTheExtensionIsListed() {
        XCTAssertTrue(KeyboardInstallation.isAdded(
            keyboards: ["ja_JP-Kana@sw=Kana", "tech.web-apps.kanaria.keyboard"],
            extensionID: "tech.web-apps.kanaria.keyboard"
        ))
    }

    func testNotAddedWhenMissing() {
        XCTAssertFalse(KeyboardInstallation.isAdded(keyboards: ["en_US@sw=QWERTY"], extensionID: "tech.web-apps.kanaria.keyboard"))
    }

    func testUnreadableListCountsAsAdded() {
        XCTAssertTrue(KeyboardInstallation.isAdded(keyboards: nil, extensionID: "tech.web-apps.kanaria.keyboard"))
    }
}
