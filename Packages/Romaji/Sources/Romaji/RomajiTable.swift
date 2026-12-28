/// Which letters make which kana
public enum RomajiTable {
    public static func kana(for letters: String) -> String? { kana[letters] }

    /// Whether more letters could still make a kana of these
    public static func isPrefix(_ letters: String) -> Bool { prefixes.contains(letters) }

    /// Letters that make one kana, for text whose own letters are not known any more
    public static func letters(for kana: Character) -> String { letters[String(kana)] ?? String(kana) }

    private static let vowels = Array("aiueo")

    private static let kana: [String: String] = {
        var table: [String: String] = [:]
        /// The five kana of a consonant, separated by spaces. "-" where there is none
        func add(_ consonants: String..., row: String) {
            let kana = row.split(separator: " ").map(String.init)
            for consonant in consonants {
                for (vowel, kana) in zip(vowels, kana) where kana != "-" { table[consonant + String(vowel)] = kana }
            }
        }
        add("", row: "あ い う え お")
        add("k", row: "か き く け こ")
        add("s", row: "さ し す せ そ")
        add("t", row: "た ち つ て と")
        add("n", row: "な に ぬ ね の")
        add("h", row: "は ひ ふ へ ほ")
        add("m", row: "ま み む め も")
        add("y", row: "や い ゆ いぇ よ")
        add("r", row: "ら り る れ ろ")
        add("w", row: "わ うぃ う うぇ を")
        add("g", row: "が ぎ ぐ げ ご")
        add("z", row: "ざ じ ず ぜ ぞ")
        add("d", row: "だ ぢ づ で ど")
        add("b", row: "ば び ぶ べ ぼ")
        add("p", row: "ぱ ぴ ぷ ぺ ぽ")
        add("c", row: "か し く せ こ")
        add("j", row: "じゃ じ じゅ じぇ じょ")
        add("f", row: "ふぁ ふぃ ふ ふぇ ふぉ")
        add("q", row: "くぁ くぃ く くぇ くぉ")
        add("v", row: "ゔぁ ゔぃ ゔ ゔぇ ゔぉ")
        add("x", "l", row: "ぁ ぃ ぅ ぇ ぉ")

        add("ky", row: "きゃ きぃ きゅ きぇ きょ")
        add("gy", row: "ぎゃ ぎぃ ぎゅ ぎぇ ぎょ")
        add("sy", row: "しゃ しぃ しゅ しぇ しょ")
        add("sh", row: "しゃ し しゅ しぇ しょ")
        add("zy", "jy", row: "じゃ じぃ じゅ じぇ じょ")
        add("ty", "cy", row: "ちゃ ちぃ ちゅ ちぇ ちょ")
        add("ch", row: "ちゃ ち ちゅ ちぇ ちょ")
        add("dy", row: "ぢゃ ぢぃ ぢゅ ぢぇ ぢょ")
        add("ts", row: "つぁ つぃ つ つぇ つぉ")
        add("th", row: "てゃ てぃ てゅ てぇ てょ")
        add("dh", row: "でゃ でぃ でゅ でぇ でょ")
        add("tw", row: "とぁ とぃ とぅ とぇ とぉ")
        add("dw", row: "どぁ どぃ どぅ どぇ どぉ")
        add("ny", row: "にゃ にぃ にゅ にぇ にょ")
        add("hy", row: "ひゃ ひぃ ひゅ ひぇ ひょ")
        add("by", row: "びゃ びぃ びゅ びぇ びょ")
        add("py", row: "ぴゃ ぴぃ ぴゅ ぴぇ ぴょ")
        add("my", row: "みゃ みぃ みゅ みぇ みょ")
        add("ry", row: "りゃ りぃ りゅ りぇ りょ")
        add("fy", row: "ふゃ ふぃ ふゅ ふぇ ふょ")
        add("vy", row: "ゔゃ ゔぃ ゔゅ ゔぇ ゔょ")
        add("kw", row: "くぁ くぃ くぅ くぇ くぉ")
        add("gw", row: "ぐぁ ぐぃ ぐぅ ぐぇ ぐぉ")
        add("sw", row: "すぁ すぃ すぅ すぇ すぉ")
        add("wh", row: "うぁ うぃ う うぇ うぉ")
        add("xy", "ly", row: "ゃ ぃ ゅ ぇ ょ")
        add("xk", "lk", row: "ゕ - - ゖ -")
        add("xt", "lt", "xts", "lts", row: "- - っ - -")
        add("xw", "lw", row: "ゎ - - - -")
        add("wy", row: "- ゐ - ゑ -")

        // n alone waits for what follows (RomajiBuffer)
        for letters in ["nn", "n'", "xn"] { table[letters] = "ん" }
        table["zh"] = "←"
        table["zj"] = "↓"
        table["zk"] = "↑"
        table["zl"] = "→"
        table["z-"] = "〜"
        table["z."] = "…"
        table["z,"] = "‥"
        table["z/"] = "・"
        table["z["] = "『"
        table["z]"] = "』"
        return table
    }()

    private static let prefixes: Set<String> = {
        var prefixes: Set<String> = []
        for letters in kana.keys {
            for length in 1..<max(letters.count, 1) { prefixes.insert(String(letters.prefix(length))) }
        }
        return prefixes
    }()

    private static let letters: [String: String] = {
        var letters: [String: String] = [:]
        for (typed, kana) in kana where kana.count == 1 {
            // The usual way: し is si, but づ is du and not something longer
            if let other = letters[kana], (other.count, other) <= (typed.count, typed) { continue }
            letters[kana] = typed
        }
        // Shorter than the others, but not how anyone writes them
        for (kana, typed) in ["か": "ka", "く": "ku", "こ": "ko", "せ": "se", "し": "si", "い": "i", "う": "u", "ん": "nn", "ー": "-"] {
            letters[kana] = typed
        }
        return letters
    }()
}
