/// The other forms of kana and letters
public enum CharacterForms {
    public static func katakana(_ text: String) -> String {
        mapScalars(text) { (0x3041...0x3096).contains($0) ? $0 + 0x60 : $0 }
    }

    /// Letters, digits and symbols of ASCII, and the yen sign
    public static func fullWidth(_ text: String) -> String {
        mapScalars(text) { (0x21...0x7E).contains($0) ? $0 + 0xFEE0 : $0 == 0xA5 ? 0xFFE5 : $0 == 0x20 ? 0x3000 : $0 }
    }

    public static func halfWidth(_ text: String) -> String {
        mapScalars(text) { (0xFF01...0xFF5E).contains($0) ? $0 - 0xFEE0 : $0 == 0xFFE5 ? 0xA5 : $0 == 0x3000 ? 0x20 : $0 }
    }

    /// ガ is ｶﾞ, two characters
    public static func halfWidthKatakana(_ text: String) -> String {
        katakana(text).unicodeScalars.map { halfWidthKana[$0] ?? halfWidth(String($0)) }.joined()
    }

    private static func mapScalars(_ text: String, _ transform: (UInt32) -> UInt32) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.unicodeScalars { scalars.append(Unicode.Scalar(transform(scalar.value)) ?? scalar) }
        return String(scalars)
    }

    private static let halfWidthKana: [Unicode.Scalar: String] = {
        var table: [Unicode.Scalar: String] = [:]
        func add(_ full: String, _ half: String, mark: String = "") {
            for (full, half) in zip(full.unicodeScalars, half.unicodeScalars) { table[full] = String(half) + mark }
        }
        add("アイウエオカキクケコサシスセソタチツテトナニヌネノ", "ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉ")
        add("ハヒフヘホマミムメモヤユヨラリルレロワヲン", "ﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜｦﾝ")
        add("ァィゥェォッャュョヮヵヶー、。「」・", "ｧｨｩｪｫｯｬｭｮﾜｶｹｰ､｡｢｣･")
        add("ガギグゲゴザジズゼゾダヂヅデドバビブベボヴ", "ｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾊﾋﾌﾍﾎｳ", mark: "ﾞ")
        add("パピプペポ", "ﾊﾋﾌﾍﾎ", mark: "ﾟ")
        return table
    }()
}
