import Conversion
import Foundation
import Syrinx

/// How the keyboard uses Syrinx: apart from SyrinxEngine so that Kanaria Dev's screen for looking up candidates
/// (Dev/App/SyrinxLookup.swift) gets the same ones
extension Converter {
    /// What the keyboard asks for while typing
    func keyboardCandidates(for reading: String, after context: String, predicts: Bool) -> [Candidate] {
        candidates(for: reading, after: context, predicts: predicts, corrects: true, now: .now)
    }

    func setUserDictionary(_ entries: [UserDictionaryEntry]) {
        userWords = entries.map {
            UserWord(reading: KanaReading.normalized($0.reading), text: $0.word, kind: UserWord.Kind($0.partOfSpeech))
        }
    }
}

extension Candidate {
    /// How many characters of the reading it stands for. Syrinx counts UTF-16 units, the keyboard characters
    func coveredCount(of reading: String) -> Int {
        String(decoding: reading.utf16.prefix(readingLength), as: UTF16.self).count
    }
}

private extension UserWord.Kind {
    init(_ partOfSpeech: PartOfSpeech) {
        self = switch partOfSpeech {
        case .noun: .noun
        case .personName: .personName
        case .placeName: .placeName
        case .godanVerb: .godanVerb
        case .ichidanVerb: .ichidanVerb
        case .adjective: .adjective
        case .shortcut: .shortcut
        case .suppressed: .suppressed
        }
    }
}

private extension CalendarTime {
    /// For the dates of words like きょう
    static var now: CalendarTime {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute], from: Date())
        return CalendarTime(year: parts.year ?? 0, month: parts.month ?? 1, day: parts.day ?? 1, hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }
}
