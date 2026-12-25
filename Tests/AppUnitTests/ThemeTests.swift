#if canImport(UIKit)
import UIKit
#endif
import XCTest
@testable import AppTestHost

final class ThemeTests: XCTestCase {
    override func setUp() { reset() }
    override func tearDown() { reset() }

    private func reset() {
        KeyboardSettings.themeID = nil
        KeyboardSettings.customThemes = []
        PaidFeatures.unlocked = []
        ThemePhotoStore.folderOverride = nil
    }

    private func custom(_ id: String = "mine", photo: String? = nil) -> KeyboardTheme {
        var theme = KeyboardTheme.presets[0]
        theme.id = id
        theme.photo = photo
        return theme
    }

    func testHexAndContrast() {
        XCTAssertEqual(ThemeColor(hex: "3478F6")?.hex, "3478F6")
        XCTAssertNil(ThemeColor(hex: "3478F"))
        XCTAssertNil(ThemeColor(hex: "+478F6"))
        XCTAssertEqual(ThemeColor.contrast("000000", "FFFFFF"), 21, accuracy: 0.01)
        XCTAssertEqual(ThemeColor.readableText(on: "FFFFFF"), "000000")
        XCTAssertEqual(ThemeColor.readableText(on: "1C1C1E"), "FFFFFF")
        XCTAssertEqual(ThemeColor.mix("000000", "FFFFFF", 0.5), "808080")
    }

    func testPresetsAreValidAndReadable() {
        XCTAssertEqual(Set(KeyboardTheme.presets.map(\.id)).count, KeyboardTheme.presets.count)
        for theme in KeyboardTheme.presets {
            XCTAssertEqual(theme.sanitized, theme, theme.name)
            for colors in [theme.light, theme.dark ?? theme.light] {
                for surface in [colors.background, colors.key, colors.functionKey] {
                    XCTAssertGreaterThan(ThemeColor.contrast(colors.text(on: surface), surface), 7, "\(theme.name) \(surface)")
                }
                XCTAssertGreaterThanOrEqual(ThemeColor.contrast(ThemeColor.accentText(on: colors.accent), colors.accent), 3, "\(theme.name) \(colors.accent)")
            }
        }
    }

    /// A theme can be chosen before buying (the app shows it), but the keyboard does not use it until then
    func testThemeIsUsedOnlyWhenUnlocked() {
        KeyboardSettings.themeID = "sakura"
        XCTAssertEqual(KeyboardSettings.chosenTheme?.id, "sakura")
        XCTAssertNil(KeyboardSettings.activeTheme)
        PaidFeatures.unlocked = [.springThemes]
        XCTAssertEqual(KeyboardSettings.activeTheme?.id, "sakura")
        KeyboardSettings.themeID = "gone"
        XCTAssertNil(KeyboardSettings.activeTheme)
    }

    #if canImport(StoreKit)
    /// Every set and the user's own themes are each sold as a product of their own
    @MainActor
    func testEveryThemeHasAProduct() {
        for feature in PaidFeature.allCases {
            XCTAssertNotNil(PurchaseStore.productID(for: feature), feature.rawValue)
        }
        XCTAssertEqual(KeyboardTheme.presets.first { $0.id == "sakura" }?.feature, .springThemes)
        XCTAssertEqual(KeyboardTheme.presets.first { $0.id == "nightsky" }?.feature, .winterThemes)
        XCTAssertEqual(custom().feature, .customThemes)
    }
    #endif

    /// Saved by the first version: must be readable whatever is added to KeyboardTheme later
    func testReadsThemeSavedByFirstVersion() throws {
        let saved = #"{"id":"a","name":"b","light":{"background":"111111","key":"222222","functionKey":"333333","accent":"444444"},"hasBackground":true,"photoFade":0.2,"keyOpacity":1}"#
        let theme = try JSONDecoder().decode(KeyboardTheme.self, from: Data(saved.utf8))
        XCTAssertEqual(theme.light.key, "222222")
        XCTAssertNil(theme.dark)
    }

    func testBackupCarriesThemesWithoutPhotos() throws {
        KeyboardSettings.customThemes = [custom(photo: "a.jpg")]
        KeyboardSettings.themeID = "mine"
        let data = try KeyboardBackup.current().fileData()
        reset()
        try KeyboardBackup.decode(data).apply()
        XCTAssertEqual(KeyboardSettings.customThemes, [custom()])
        XCTAssertEqual(KeyboardSettings.themeID, "mine")

        // A theme already here keeps its photo
        KeyboardSettings.customThemes = [custom(photo: "b.jpg")]
        try KeyboardBackup.decode(data).apply()
        XCTAssertEqual(KeyboardSettings.customThemes, [custom(photo: "b.jpg")])
    }

    /// A photo needs the background even in a theme that colors only the keys
    func testPhotoAlwaysHasBackground() {
        var theme = custom()
        theme.hasBackground = false
        XCTAssertFalse(theme.drawsBackground)
        theme.photo = "a.jpg"
        XCTAssertTrue(theme.drawsBackground)
    }

    func testSanitizedRejectsBadColorsAndLimitsNumbers() {
        var theme = custom()
        theme.keyOpacity = 0
        theme.photoFade = 5
        XCTAssertEqual(theme.sanitized?.keyOpacity, KeyboardTheme.keyOpacityRange.lowerBound)
        XCTAssertEqual(theme.sanitized?.photoFade, KeyboardTheme.photoFadeRange.upperBound)
        theme.light.key = "white"
        XCTAssertNil(theme.sanitized)
    }

    #if canImport(UIKit)
    func testPhotosAreShrunkAndUnusedOnesRemoved() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        ThemePhotoStore.folderOverride = folder
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let original = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 2000), format: format).jpegData(withCompressionQuality: 0.5) {
            UIColor.red.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 3000, height: 2000))
        }
        let small = try XCTUnwrap(ThemePhoto.shrink(original))
        XCTAssertEqual(UIImage(data: small)?.size, CGSize(width: 1500, height: 1000))
        XCTAssertNil(ThemePhoto.shrink(Data("not a photo".utf8)))

        let (kept, unused) = (try ThemePhotoStore.save(small), try ThemePhotoStore.save(small))
        ThemePhotoStore.removeUnused(by: [custom(photo: kept)])
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(kept).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent(unused).path))
        XCTAssertNil(ThemePhotoStore.url("../secret.jpg"))
    }
    #endif
}
