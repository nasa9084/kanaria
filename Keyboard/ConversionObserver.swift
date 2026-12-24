import Conversion
import Foundation

/// Hears what is committed and deleted. Kanaria has none (KeyboardState.conversionObserver stays nil);
/// Kanaria Dev sets one that keeps a record for developing the conversion (Dev/Keyboard/InputRecorder.swift).
/// didCommit and willDelete are called on the main thread, and never for fields such as passwords
protocol ConversionObserver: AnyObject {
    func didCommit(_ commit: ConversionCommit)
    /// A character of the text field (toLineStart: everything up to the start of the line) is about to be deleted,
    /// with nothing being composed. textBefore: the text before the cursor, as far as iOS gives it
    func willDelete(toLineStart: Bool, textBefore: String)
    /// The engine made candidates, which took `time`. Called on the converter queue
    func didConvert(time: TimeInterval, engine: KeyboardSettings.ConversionEngineKind)
}

/// One commit: a candidate, or the text as typed
struct ConversionCommit {
    /// Counts up with each composition. Commits of the parts of one composition have the same number
    var composition: Int
    /// The composing text just before the commit. Its cursor is the end of the range converted
    var composing: ComposingBuffer
    /// The text before the composing text
    var leftContext: String
    /// What was entered
    var text: String
    /// The index of the chosen candidate (nil: committed as typed)
    var chosen: Int?
    /// The candidates on screen (empty if those for the current text had not arrived)
    var candidates: [ConversionCandidate]
    /// The engine that gave them (nil if there are none). Not always the one chosen in the settings, which may not have started
    var engine: KeyboardSettings.ConversionEngineKind?
    var usesZenzai: Bool
}
