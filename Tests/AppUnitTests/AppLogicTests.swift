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
        XCTAssertEqual(defaults.dictionary(forKey: "keyboard.flickDistanceOverrides")?["delete"] as? Double, 48)
    }

    /// Before 1.1 the delete key's distance was its own setting. It becomes the delete key's per-key setting
    func testLegacyDeleteFlickDistanceBecomesPerKeySetting() {
        defer { KeyboardSettings.flickDistanceOverrides = [:] }
        KeyboardSettings.flickDistanceOverrides = [:]
        let defaults = AppGroup.defaults
        defaults.set(64.0, forKey: "keyboard.deleteFlickDistance")
        XCTAssertEqual(KeyboardSettings.deleteFlickDistance, 64)
        XCTAssertEqual(KeyboardSettings.flickDistanceOverrides, ["delete": 64])
        // Saving the per-key settings keeps it and drops the old key
        KeyboardSettings.flickDistanceOverrides = KeyboardSettings.flickDistanceOverrides.merging(["kana/あ": 20]) { $1 }
        XCTAssertNil(defaults.object(forKey: "keyboard.deleteFlickDistance"))
        XCTAssertEqual(KeyboardSettings.flickDistanceOverrides, ["delete": 64, "kana/あ": 20])
        // The old default (32) means "not changed"
        KeyboardSettings.flickDistanceOverrides = [:]
        defaults.set(32.0, forKey: "keyboard.deleteFlickDistance")
        XCTAssertEqual(KeyboardSettings.flickDistanceOverrides, [:])
        XCTAssertEqual(KeyboardSettings.deleteFlickDistance, KeyboardSettings.defaultDeleteFlickDistance)
        defaults.removeObject(forKey: "keyboard.deleteFlickDistance")
    }

    /// The delete key does not follow the setting for all keys, and has its own range
    func testDeleteKeyHasItsOwnDefaultAndRange() {
        defer {
            KeyboardSettings.flickDistance = FlickSensitivity.defaultDistance
            KeyboardSettings.flickDistanceOverrides = [:]
        }
        KeyboardSettings.flickDistance = 8
        XCTAssertEqual(KeyboardSettings.flickDistance(for: FlickSensitivity.deleteKeyID), 32)
        KeyboardSettings.flickDistanceOverrides = ["delete": 60, "kana/あ": 60]
        XCTAssertEqual(KeyboardSettings.flickDistanceOverrides["delete"], 60)
        XCTAssertEqual(KeyboardSettings.flickDistanceOverrides["kana/あ"], FlickSensitivity.range.upperBound)
        KeyboardSettings.deleteFlickDistance = KeyboardSettings.defaultDeleteFlickDistance
        XCTAssertNil(KeyboardSettings.flickDistanceOverrides["delete"], "ふつうに戻したら個別の設定は消える")
        XCTAssertTrue(FlickSensitivity.allKeyIDs.contains("delete"))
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

    func testOuterScreenDefaultsAndUnusableStoredValues() {
        let keys = ["outerAlignment", "qwertyOuterAlignment", "outerWidth", "qwertyOuterWidth"].map { "keyboard.\($0)" }
        defer { keys.forEach { AppGroup.defaults.removeObject(forKey: $0) } }
        keys.forEach { AppGroup.defaults.removeObject(forKey: $0) }
        XCTAssertEqual(KeyboardSettings.outerAlignment, .stretch)
        XCTAssertEqual(KeyboardSettings.qwertyOuterAlignment, .stretch)
        XCTAssertEqual(KeyboardSettings.outerWidth, 400)
        // "Both sides" is only for wide screens
        AppGroup.defaults.set("both", forKey: "keyboard.outerAlignment")
        AppGroup.defaults.set("both", forKey: "keyboard.qwertyOuterAlignment")
        AppGroup.defaults.set(500.0, forKey: "keyboard.outerWidth")
        AppGroup.defaults.set(100.0, forKey: "keyboard.qwertyOuterWidth")
        XCTAssertEqual(KeyboardSettings.outerAlignment, .stretch)
        XCTAssertNil(KeyboardSettings.qwertyOuterAlignmentIfSet)
        XCTAssertEqual(KeyboardSettings.outerWidth, 400)
        XCTAssertNil(KeyboardSettings.qwertyOuterWidthIfSet)
        // The QWERTY keyboard's width follows the flick keyboard's until chosen on its own
        KeyboardSettings.outerWidth = 360
        XCTAssertEqual(KeyboardSettings.qwertyOuterWidth, 360)
        KeyboardSettings.qwertyOuterWidth = 430
        KeyboardSettings.outerWidth = 350
        XCTAssertEqual(KeyboardSettings.qwertyOuterWidth, 430)
    }

    func testWideWidthAndGapDefaultsAndUnusableStoredValues() {
        let keys = ["wideWidth", "qwertyWideWidth", "sideGap", "qwertySideGap"].map { "keyboard.\($0)" }
        defer { keys.forEach { AppGroup.defaults.removeObject(forKey: $0) } }
        keys.forEach { AppGroup.defaults.removeObject(forKey: $0) }
        XCTAssertEqual(KeyboardSettings.wideWidth, 440)
        XCTAssertEqual(KeyboardSettings.sideGap, 150)
        keys.forEach { AppGroup.defaults.set(1000.0, forKey: $0) }
        XCTAssertEqual(KeyboardSettings.wideWidth, 440)
        XCTAssertNil(KeyboardSettings.qwertyWideWidthIfSet)
        XCTAssertEqual(KeyboardSettings.sideGap, 150)
        XCTAssertNil(KeyboardSettings.qwertySideGapIfSet)
        // QWERTY follows the flick keyboard until chosen on its own
        KeyboardSettings.wideWidth = 500
        KeyboardSettings.sideGap = 100
        XCTAssertEqual(KeyboardSettings.qwertyWideWidth, 500)
        XCTAssertEqual(KeyboardSettings.qwertySideGap, 100)
        KeyboardSettings.qwertyWideWidth = 600
        KeyboardSettings.qwertySideGap = 200
        KeyboardSettings.wideWidth = 400
        KeyboardSettings.sideGap = 50
        XCTAssertEqual(KeyboardSettings.qwertyWideWidth, 600)
        XCTAssertEqual(KeyboardSettings.qwertySideGap, 200)
    }

    func testOnlyModelsKnownNotToFoldAreTreatedAsFlat() {
        // iPhone XS, 16 Pro, Air, 17e, 18 Pro, 18 Pro Max (two), and not an iPhone
        for model in ["iPhone11,2", "iPhone17,1", "iPhone18,4", "iPhone18,5", "iPhone19,2", "iPhone19,3", "iPhone19,7", "iPad16,3", "arm64"] {
            XCTAssertFalse(DeviceModel.mayFold(model), model)
        }
        // The iPhone Duo, and models released later
        for model in ["iPhone19,4", "iPhone19,9", "iPhone20,1", "iPhoneX"] {
            XCTAssertTrue(DeviceModel.mayFold(model), model)
        }
    }

    func testChoicesContainDefaults() {
        XCTAssertTrue(KeyboardSettings.accentColorChoices.contains { $0.hex == KeyboardSettings.defaultAccentColor })
        XCTAssertTrue(FlickSensitivity.isValid(KeyboardSettings.defaultDeleteFlickDistance, for: FlickSensitivity.deleteKeyID))
    }

    func testAppGroupIDIsDerivedFromBundleID() {
        XCTAssertEqual(AppGroup.id, "group." + (Bundle.main.bundleIdentifier ?? AppGroup.baseBundleID))
    }

    /// Snippets saved before categories existed are in no category
    func testSnippetsWithoutCategoryAreRead() {
        AppGroup.defaults.set(Data(#"[{"id":"6F1B8A6E-6C3A-4B7E-9C39-0F6C2E1D5A11","text":"a"}]"#.utf8), forKey: "keyboard.snippets")
        XCTAssertEqual(SnippetStore.load().map(\.text), ["a"])
        XCTAssertNil(SnippetStore.load().first?.category)
        let snippets = [Snippet(text: "a"), Snippet(text: "b", category: "仕事")]
        SnippetStore.save(snippets)
        XCTAssertEqual(SnippetStore.load(), snippets)
    }

    func testSnippetGroupsPutCategoriesFirst() {
        let snippets = [
            Snippet(text: "1"), Snippet(text: "2", category: "仕事"), Snippet(text: "3", category: "家"),
            Snippet(text: "4", category: "仕事"), Snippet(text: "5"),
        ]
        XCTAssertEqual(snippets.groups.map(\.category), ["仕事", "家", nil])
        XCTAssertEqual(snippets.groups.map { $0.snippets.map(\.text) }, [["2", "4"], ["3"], ["1", "5"]])
        XCTAssertEqual([Snippet]().groups, [])
        // Without categories the order does not change
        let plain = [Snippet(text: "1"), Snippet(text: "2")]
        XCTAssertEqual([Snippet](groups: plain.groups), plain)
    }

    func testPuttingASnippetInACategory() {
        var snippets = [Snippet(text: "1", category: "仕事"), Snippet(text: "2", category: "仕事"), Snippet(text: "3")]
        // Editing only the text keeps the place
        snippets[0].text = "1a"
        snippets.put(snippets[0])
        XCTAssertEqual(snippets.map(\.text), ["1a", "2", "3"])
        // A changed category puts it at the end of that category
        var moved = snippets[2]
        moved.category = "仕事"
        snippets.put(moved)
        snippets.put(Snippet(text: "4"))
        snippets.put(Snippet(text: "5", category: "家"))
        XCTAssertEqual(snippets.map(\.text), ["1a", "2", "3", "5", "4"])
        XCTAssertEqual(snippets.categories, ["仕事", "家"])
    }

    func testMovingAndRenamingCategories() {
        var snippets = [Snippet(text: "1", category: "仕事"), Snippet(text: "2", category: "家"), Snippet(text: "3")]
        snippets.moveCategory("家", by: -1)
        XCTAssertEqual(snippets.map(\.text), ["2", "1", "3"])
        // Not past either end: the snippets in no category stay last
        snippets.moveCategory("家", by: -1)
        snippets.moveCategory("仕事", by: 1)
        XCTAssertEqual(snippets.map(\.text), ["2", "1", "3"])
        snippets.renameCategory("仕事", to: "会社")
        XCTAssertEqual(snippets.categories, ["家", "会社"])
        snippets.renameCategory("会社", to: "家")
        XCTAssertEqual(snippets.categories, ["家"])
        XCTAssertEqual(snippets.map(\.text), ["2", "1", "3"])
    }

    func testCategoryName() {
        XCTAssertEqual(Snippet.categoryName(" 仕事\n用 "), "仕事 用")
        XCTAssertNil(Snippet.categoryName(" \n"))
        XCTAssertEqual(Snippet.categoryName(String(repeating: "x", count: 200))?.count, Snippet.maxCategoryLength)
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

    /// Detailed kinds are written only while turned on, with a tag that the log screen reads back
    func testKeyboardLogDetailedKinds() throws {
        try XCTSkipIf(
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) == nil,
            "App Group の場所が使えない（テスト用アプリの entitlements が効いていない）"
        )
        defer {
            AppGroup.defaults.removeObject(forKey: "keyboard.log.record.keyTouch")
            KeyboardLog.clear()
        }
        KeyboardLog.clear()
        XCTAssertTrue(KeyboardLog.isRecording(.general))
        // Until changed, none of the detailed kinds are written
        for category in KeyboardLog.Category.allCases where category.isOptional {
            AppGroup.defaults.removeObject(forKey: "keyboard.log.record.\(category.rawValue)")
        }
        XCTAssertFalse(KeyboardLog.isRecording(.candidateBar))
        XCTAssertFalse(KeyboardLog.isRecording(.keyTouch))
        XCTAssertFalse(KeyboardLog.isRecording(.conversion))
        KeyboardLog.setRecording(.keyTouch, false)
        KeyboardLog.add(.keyTouch, "書かれないタッチ")
        KeyboardLog.add("動作の行")
        KeyboardLog.setRecording(.keyTouch, true)
        KeyboardLog.add(.keyTouch, "⚠️ 書かれるタッチ")
        KeyboardLog.flush()
        let entries = KeyboardLog.load()
        XCTAssertEqual(entries.map(\.category), [.keyTouch, .general])
        XCTAssertTrue(entries[0].line.contains("] [タッチ] ⚠️ 書かれるタッチ"), entries[0].line)
        XCTAssertTrue(entries[0].isWarning)
        XCTAssertFalse(entries[1].isWarning)
        // Only the chosen lines, oldest first
        XCTAssertEqual(KeyboardLog.text(of: entries.filter { $0.category == .general }), entries[1].line + "\n")
        XCTAssertEqual(KeyboardLog.text(of: []), "")
        // Just written, so within the last minute
        let date = try XCTUnwrap(entries[0].date())
        XCTAssertLessThan(abs(date.timeIntervalSinceNow), 60)
    }

    /// The time at a line's head has no year; it is the year that does not put it in the future
    func testKeyboardLogLineDateAcrossNewYear() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 0, minute: 5)))
        let lastYear = try XCTUnwrap(KeyboardLog.date(ofLine: "12/31 23:58:00.000 [20MB] 閉じる", now: now))
        XCTAssertEqual(calendar.component(.year, from: lastYear), 2026)
        let thisYear = try XCTUnwrap(KeyboardLog.date(ofLine: "01/01 00:04:00.000 [20MB] 表示", now: now))
        XCTAssertEqual(calendar.component(.year, from: thisYear), 2027)
        XCTAssertNil(KeyboardLog.date(ofLine: "壊れた行", now: now))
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
        for name in ["Syrinx", "AzooKeyKanaKanjiConverter", "llama.cpp", "ZenzInfer", "Zig", "zenz-v3.2-small", "zenz-v3.2-xsmall", "marisa-trie", "Swift Collections", "Mozc", "Protocol Buffers", "Abseil"] {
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
