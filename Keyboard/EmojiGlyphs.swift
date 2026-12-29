import CoreText
import UIKit

extension EmojiModel {
    /// Whether this can be displayed as a single emoji on this iOS.
    /// Newer emoji split into several emoji or turn into "?" on older iOS, so exclude them
    static func isSupported(_ emoji: String) -> Bool {
        let text = NSAttributedString(string: emoji, attributes: [.font: UIFont.systemFont(ofSize: 20)])
        let line = CTLineCreateWithAttributedString(text)
        guard CTLineGetGlyphCount(line) == 1,
              let run = (CTLineGetGlyphRuns(line) as? [CTRun])?.first,
              let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String]
        else { return false }
        // swiftlint:disable:next force_cast
        let name = CTFontCopyPostScriptName(font as! CTFont) as String
        return name.contains("Emoji")
    }
}
