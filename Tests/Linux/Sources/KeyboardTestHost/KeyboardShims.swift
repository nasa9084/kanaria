import Conversion
import Foundation

// What stands in on Linux for the parts of the keyboard that draw, look at fonts, or convert

/// Its sizes are in KeyboardGeometry.swift
enum KeyboardView {}

extension EmojiModel {
    static func isSupported(_ emoji: String) -> Bool { true }
}

struct MissingGlyphs {
    func removed(from candidates: [ConversionCandidate]) -> [ConversionCandidate] { candidates }
}

/// Offers what was typed. Tests that look at the candidates bring an engine of their own (EngineFactory.available)
class EchoEngine: ConversionEngine {
    func candidates(for request: ConversionRequest) -> [ConversionCandidate] {
        [ConversionCandidate(text: request.reading, coveredCount: request.reading.count, kind: .reading, reading: request.reading)]
    }

    func commit(_ candidate: ConversionCandidate, learns: Bool) {}
    func endComposition() {}
    func saveLearning() {}
    func resetLearning() {}
    func setUserDictionary(_ entries: [UserDictionaryEntry]) {}
}

final class AzooKeyEngine: EchoEngine {
    init(learningDirectory: URL) {}
}

final class SyrinxEngine: EchoEngine {}

final class MozcEngine: EchoEngine {
    static let dataURL: URL? = nil

    init(profileDirectory: URL, usesToggleTable: Bool) {}
}
