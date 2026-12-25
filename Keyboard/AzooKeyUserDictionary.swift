import Conversion
import Foundation
import KanaKanjiConverterModuleWithDefaultDictionary

/// The user dictionary in the form azooKey takes.
///
/// azooKey only looks words up by reading; it does not inflect them. So a verb or an adjective is passed as one word per
/// inflected form (ググる, ググら, ググっ...), each with the context ID of that form, as in azooKey's own dictionary.
/// The IDs are the ones of IPADIC (left-id.def of MeCab), which azooKey's dictionary uses
struct AzooKeyUserDictionary {
    /// The words for importDynamicUserDictionary
    let elements: [DicdataElement]
    /// The abbreviations by reading (katakana). Not in `elements`, where they would also be used inside sentences
    let shortcuts: [String: [String]]

    /// The weight of azooKey's own user dictionary
    static let value: PValue = -5
    /// Inflected forms other than the dictionary form are weaker, about the weight of common verbs in azooKey's dictionary,
    /// so that the dictionary form is the one predicted
    static let inflectedValue: PValue = -7
    /// A bare stem (エモ of エモい) is short and complete on its own, so it would come before common phrases (えも → 絵も)
    static let stemValue: PValue = -9

    init(_ entries: [UserDictionaryEntry]) {
        var elements: [DicdataElement] = []
        var shortcuts: [String: [String]] = [:]
        for (entry, converted) in zip(entries, UserDictionary.converterEntries(entries)) {
            let (word, ruby) = converted
            func add(_ word: String, _ ruby: String, cid: Int, value: PValue = Self.value) {
                elements.append(DicdataElement(word: word, ruby: ruby, cid: cid, mid: MIDData.一般.mid, value: value))
            }
            switch entry.partOfSpeech {
            case .shortcut:
                shortcuts[ruby, default: []].append(word)
            case .personName:
                add(word, ruby, cid: CIDData.人名一般.cid)
            case .placeName:
                add(word, ruby, cid: CIDData.地名一般.cid)
            case .godanVerb, .ichidanVerb, .adjective:
                guard entry.partOfSpeech.accepts(word: entry.word, reading: entry.reading), let ending = entry.reading.last,
                      let forms = Self.forms(entry.partOfSpeech, ending: ending)
                else {
                    add(word, ruby, cid: Self.nounCID)
                    continue
                }
                let wordStem = String(word.dropLast())
                let rubyStem = String(ruby.dropLast())
                for form in forms {
                    add(wordStem + form.ending, rubyStem + form.ending.katakana, cid: form.cid,
                        value: form.isDictionaryForm ? Self.value : form.ending.isEmpty ? Self.stemValue : Self.inflectedValue)
                }
            case .noun:
                add(word, ruby, cid: Self.nounCID)
            case .suppressed:
                // Kept out of the candidates by AzooKeyEngine
                continue
            }
        }
        self.elements = elements
        self.shortcuts = shortcuts
    }

    /// Proper noun, like azooKey's own user dictionary. する follows it as well as it does サ変接続
    static let nounCID = CIDData.固有名詞.cid

    // MARK: - Inflection

    struct Form: Equatable {
        /// What replaces the last kana of the dictionary form (hiragana)
        var ending: String
        var cid: Int
        var isDictionaryForm = false
    }

    static func forms(_ partOfSpeech: PartOfSpeech, ending: Character) -> [Form]? {
        switch partOfSpeech {
        case .godanVerb: godan[ending]
        case .ichidanVerb: ichidan
        case .adjective: adjective
        case .noun, .personName, .placeName, .shortcut, .suppressed: nil
        }
    }

    /// 五段, by the last kana
    private static let godan: [Character: [Form]] = [
        "く": godanForms("くかこきいけ", contraction: "きゃ", cids: (679, 683, 681, 689, 687, 675, 685, 677)),
        "ぐ": godanForms("ぐがごぎいげ", contraction: "ぎゃ", cids: (723, 725, 724, 728, 727, 721, 726, 722)),
        // The form before た is the same as the one before ます (話し)
        "す": [
            Form(ending: "す", cid: 731, isDictionaryForm: true), Form(ending: "さ", cid: 733), Form(ending: "そ", cid: 732),
            Form(ending: "し", cid: 735), Form(ending: "せ", cid: 729), Form(ending: "せ", cid: 734), Form(ending: "しゃ", cid: 730),
        ],
        "つ": godanForms("つたとちって", contraction: "ちゃ", cids: (738, 740, 739, 743, 742, 736, 741, 737)),
        "ぬ": godanForms("ぬなのにんね", contraction: "にゃ", cids: (746, 748, 747, 751, 750, 744, 749, 745)),
        "ぶ": godanForms("ぶばぼびんべ", contraction: "びゃ", cids: (754, 756, 755, 759, 758, 752, 757, 753)),
        "む": godanForms("むまもみんめ", contraction: "みゃ", cids: (762, 764, 763, 767, 766, 760, 765, 761)),
        // ググんない and ググんの, besides the usual forms
        "る": godanForms("るらろりっれ", contraction: "りゃ", cids: (772, 780, 778, 788, 786, 768, 784, 770))
            + [Form(ending: "ん", cid: 782), Form(ending: "ん", cid: 774)],
        "う": [
            Form(ending: "う", cid: 817, isDictionaryForm: true), Form(ending: "わ", cid: 823), Form(ending: "お", cid: 820),
            Form(ending: "い", cid: 832), Form(ending: "っ", cid: 829), Form(ending: "え", cid: 814), Form(ending: "え", cid: 826),
        ],
    ]

    /// kana: 基本形, 未然形 (before ない), 未然ウ接続 (before う), 連用形 (before ます), 連用タ接続 (before た), 仮定形 (before ば), one each.
    /// 命令形 is written like 仮定形. contraction: 仮定縮約 (ググりゃ). cids: in the same order, with 命令形 after 仮定形
    private static func godanForms(
        _ kana: String, contraction: String, cids: (Int, Int, Int, Int, Int, Int, Int, Int)
    ) -> [Form] {
        let kana = kana.map(String.init)
        return [
            Form(ending: kana[0], cid: cids.0, isDictionaryForm: true), Form(ending: kana[1], cid: cids.1),
            Form(ending: kana[2], cid: cids.2), Form(ending: kana[3], cid: cids.3), Form(ending: kana[4], cid: cids.4),
            Form(ending: kana[5], cid: cids.5), Form(ending: kana[5], cid: cids.6), Form(ending: contraction, cid: cids.7),
        ]
    }

    private static let ichidan: [Form] = [
        Form(ending: "る", cid: 619, isDictionaryForm: true), Form(ending: "", cid: 622), Form(ending: "", cid: 625),
        Form(ending: "よ", cid: 621), Form(ending: "れ", cid: 617), Form(ending: "ろ", cid: 623), Form(ending: "よ", cid: 624),
        Form(ending: "りゃ", cid: 618), Form(ending: "ん", cid: 620),
    ]

    private static let adjective: [Form] = [
        Form(ending: "い", cid: 19, isDictionaryForm: true), Form(ending: "かっ", cid: 33), Form(ending: "く", cid: 35),
        Form(ending: "くっ", cid: 35), Form(ending: "けれ", cid: 13), Form(ending: "かろ", cid: 25), Form(ending: "から", cid: 27),
        Form(ending: "けりゃ", cid: 15), Form(ending: "きゃ", cid: 17), Form(ending: "き", cid: 21), Form(ending: "", cid: 11),
    ]

    /// The context IDs of the forms that something must follow (ググっ, エモかっ)
    private static let unfinishedCIDs: Set<Int> = {
        let all = godan.values.flatMap { $0 } + ichidan + adjective
        return Set(all.filter { !$0.isDictionaryForm }.map(\.cid))
    }()

    // MARK: - Candidates

    /// Drops the predictions that end in an unfinished form of a registered word: typing ぐぐ should predict ググる, not ググっ.
    /// Kept when typed as such (ぐぐっ), like the words of the bundled dictionary
    static func withoutUnfinishedPredictions(_ candidates: [Candidate], typed: String) -> [Candidate] {
        candidates.filter { candidate in
            guard let last = candidate.data.last, last.metadata.contains(.isFromUserDictionary), unfinishedCIDs.contains(last.rcid)
            else { return true }
            return AzooKeyEngine.fit(candidate.data.map(\.ruby).joined(), typed: typed) != .prediction
        }
    }

    /// Puts the abbreviations whose reading is exactly the typed text first
    func addingShortcuts(to candidates: [Candidate], typed: String) -> [Candidate] {
        guard let words = shortcuts[typed.katakana], !words.isEmpty else { return candidates }
        let added = words.map { word in
            Candidate(
                text: word, value: Self.value, composingCount: .surfaceCount(typed.count), lastMid: MIDData.一般.mid,
                data: [DicdataElement(word: word, ruby: typed.katakana, cid: CIDData.固有名詞.cid, mid: MIDData.一般.mid, value: Self.value)],
                // Learned, it would come up inside sentences like any other word
                isLearningTarget: false
            )
        }
        return added + candidates.filter { !words.contains($0.text) }
    }
}

private extension String {
    var katakana: String { self.applyingTransform(.hiraganaToKatakana, reverse: false) ?? self }
}
