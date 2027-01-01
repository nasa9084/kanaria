import CoreText
import SwiftUI
import UIKit

extension KeyFont {
    /// The font for text of this size (larger by `scale`). The system font if it cannot be loaded
    func uiFont(size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        let isBold = weight.rawValue >= UIFont.Weight.semibold.rawValue
        guard let name = isBold ? boldPostScriptName ?? postScriptName : postScriptName,
              KeyFontLoader.load(name, isBundled: isBundled), let font = UIFont(name: name, size: size * scale)
        else { return .systemFont(ofSize: size, weight: weight) }
        // A character the font does not have comes from the Japanese system font, not from one for another language
        let fallback = UIFontDescriptor(fontAttributes: [.name: "HiraginoSans-W3"])
        return UIFont(descriptor: font.fontDescriptor.addingAttributes([.cascadeList: [fallback]]), size: size * scale)
    }

    /// How far to move text up, as part of the text's size, so that the characters come to the middle of their line.
    /// Many of the fonts leave more room above than below, and would sit low on the keys
    var rise: CGFloat { KeyFontLoader.rise(of: self) * scale }
}

/// Makes the fonts in the app usable in this process. Only a font that is used is opened, and iOS reads it from the file as needed
enum KeyFontLoader {
    private static let lock = NSLock()
    private static var loaded: [String: Bool] = [:]
    private static var rises: [String: CGFloat] = [:]

    static func load(_ name: String, isBundled: Bool) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let result = loaded[name] { return result }
        var result = !isBundled && UIFont(name: name, size: 17) != nil
        if isBundled, let url = url(of: name) {
            // Fails when it is already registered (the app's own font), which is as good
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            result = UIFont(name: name, size: 17) != nil
        }
        if !result { KeyboardLog.add("⚠️ フォント \(name) を読めないので、標準のフォントで出す") }
        loaded[name] = result
        return result
    }

    /// In the app itself; the keyboard is in the app's PlugIns folder and reads it from there, so the app carries one copy
    static func url(of name: String) -> URL? {
        let bundle = Bundle.main
        let files = ["ttf", "otf"].map { "\(name).\($0)" }
        if let url = files.lazy.compactMap({ bundle.url(forResource: $0, withExtension: nil) }).first { return url }
        guard bundle.bundleURL.pathExtension == "appex" else { return nil }
        let app = bundle.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        return files.map { app.appendingPathComponent($0) }.first { FileManager.default.isReadableFile(atPath: $0.path) }
    }

    static func rise(of font: KeyFont) -> CGFloat {
        guard let name = font.postScriptName, load(name, isBundled: font.isBundled) else { return 0 }
        lock.lock()
        defer { lock.unlock() }
        if let rise = rises[name] { return rise }
        let sample = CTFontCreateWithName(name as CFString, 100, nil)
        var character = Array("あ".utf16)
        var glyph = CGGlyph()
        var rise: CGFloat = 0
        if CTFontGetGlyphsForCharacters(sample, &character, &glyph, 1) {
            let bounds = CTFontGetBoundingRectsForGlyphs(sample, .horizontal, &glyph, nil, 1)
            rise = ((CTFontGetAscent(sample) - CTFontGetDescent(sample)) / 2 - bounds.midY) / 100
        }
        rises[name] = rise
        return rise
    }
}

private struct KeyFontKey: EnvironmentKey {
    static let defaultValue = KeyFont.standard
}

private struct CandidateFontKey: EnvironmentKey {
    static let defaultValue = KeyFont.standard
}

extension EnvironmentValues {
    /// The font of the characters on the keys, chosen in the settings (set by KeyboardView)
    var keyFont: KeyFont {
        get { self[KeyFontKey.self] }
        set { self[KeyFontKey.self] = newValue }
    }

    /// The font of the candidates and the snippets
    var candidateFont: KeyFont {
        get { self[CandidateFontKey.self] }
        set { self[CandidateFontKey.self] = newValue }
    }
}

extension View {
    /// In place of `.font(.system(size:weight:))` for text in a font chosen for the keyboard
    @ViewBuilder func font(_ font: KeyFont, size: CGFloat, weight: Font.Weight = .regular) -> some View {
        if font == .standard {
            self.font(.system(size: size, weight: weight))
        } else {
            // None of the fonts has a medium weight
            self.font(Font(font.uiFont(size: size) as CTFont)).offset(y: -font.rise * size)
        }
    }
}
