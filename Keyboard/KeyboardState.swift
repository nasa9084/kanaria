import AudioToolbox
import Conversion
import SwiftUI
import UIKit

/// Keyboard state and input handling. Kana-kanji conversion is left to a ConversionEngine (azooKey)
final class KeyboardState: ObservableObject {
    enum Tab {
        case kana
        case english
        case number

        /// The name shown on the switch key
        var title: String {
            switch self {
            case .kana: "あいう"
            case .english: "ABC"
            case .number: "☆123"
            }
        }
    }

    /// The key layout. Switched with the globe key
    enum Layout: String {
        case flick
        case qwerty
    }

    /// QWERTY shift state
    enum Shift {
        case off
        /// Capitalize only the next character
        case once
        /// Stay capitalized
        case locked
    }

    private static let layoutKey = "keyboard.layout"

    @Published var tab: Tab = .kana
    /// Use the layout that was last used next time too
    @Published private(set) var layout =
        Layout(rawValue: UserDefaults.standard.string(forKey: layoutKey) ?? "") ?? .flick
    @Published private(set) var shift: Shift = .off
    /// Page of QWERTY numbers and symbols (0: numbers, 1: symbols)
    @Published private(set) var symbolPage = 0

    init() {
        Self.liveCount += 1
        KeyboardLog.add("状態を作成（生きている数: \(Self.liveCount)）")
        // QWERTY has no Japanese, so start with English
        if layout == .qwerty {
            tab = .english
        }
        snippetMenu.keyboardHeight = keyboardHeight
    }

    deinit {
        Self.liveCount -= 1
        KeyboardLog.add("状態を破棄（生きている数: \(Self.liveCount)）")
    }
    @Published var needsGlobeKey = false
    @Published private(set) var candidates: [ConversionCandidate] = []
    @Published private(set) var isComposing = false
    /// Flick display, candidate selection, and confirm key colors (read from the app's settings)
    @Published private(set) var accent = Color(hex: KeyboardSettings.accentColor)
    /// How the keys look (read from the app's settings)
    @Published private(set) var keyStyle = KeyboardSettings.keyStyle
    /// The colors for the whole keyboard (nil: the standard ones), and the photo behind the keys
    @Published private(set) var theme = KeyboardSettings.activeTheme
    @Published private(set) var themePhoto: UIImage?
    /// Where to place the keyboard on wide screens, for each layout
    @Published private(set) var flickWideAlignment = KeyboardSettings.wideAlignment
    @Published private(set) var qwertyWideAlignment = KeyboardSettings.qwertyWideAlignment
    /// Where to place the keyboard on wide screens (for the layout in use)
    var wideAlignment: KeyboardSettings.WideAlignment {
        layout == .qwerty ? qwertyWideAlignment : flickWideAlignment
    }
    /// The keyboard's width there when narrowed, and the space between the two sides when the keys are on both sides
    @Published private(set) var flickWideWidth = CGFloat(KeyboardSettings.wideWidth)
    @Published private(set) var qwertyWideWidth = CGFloat(KeyboardSettings.qwertyWideWidth)
    @Published private(set) var flickSideGap = CGFloat(KeyboardSettings.sideGap)
    @Published private(set) var qwertySideGap = CGFloat(KeyboardSettings.qwertySideGap)
    var wideWidth: CGFloat {
        layout == .qwerty ? qwertyWideWidth : flickWideWidth
    }
    var sideGap: CGFloat {
        layout == .qwerty ? qwertySideGap : flickSideGap
    }
    /// The same for the outer screen of the iPhone Duo, and the widths when narrowed there
    @Published private(set) var flickOuterAlignment = KeyboardSettings.outerAlignment
    @Published private(set) var qwertyOuterAlignment = KeyboardSettings.qwertyOuterAlignment
    @Published private(set) var flickOuterWidth = CGFloat(KeyboardSettings.outerWidth)
    @Published private(set) var qwertyOuterWidth = CGFloat(KeyboardSettings.qwertyOuterWidth)
    var outerAlignment: KeyboardSettings.WideAlignment {
        layout == .qwerty ? qwertyOuterAlignment : flickOuterAlignment
    }
    var outerWidth: CGFloat {
        layout == .qwerty ? qwertyOuterWidth : flickOuterWidth
    }
    /// Show a row of digits above the QWERTY letters (read from the app's settings)
    @Published private(set) var qwertyNumberRow = KeyboardSettings.qwertyNumberRow
    /// Flick down on the QWERTY top letter row to enter digits (read from the app's settings)
    @Published private(set) var qwertyFlickDigits = KeyboardSettings.qwertyFlickDigits
    /// Flick up on a QWERTY letter key for its uppercase letter (read from the app's settings)
    @Published private(set) var qwertyFlickUppercase = KeyboardSettings.qwertyFlickUppercase
    /// The symbols on the keys of the QWERTY numbers/symbols pages (read from the app's settings)
    @Published private(set) var symbolLayout = KeyboardSettings.symbolLayout
    /// The symbols on the flicks of the kana and QWERTY letter keys, chosen in the settings
    @Published private(set) var flickSymbols = KeyboardSettings.flickSymbols
    /// Whether those symbols are shown small on the keys
    @Published private(set) var flickSymbolHints = KeyboardSettings.flickSymbolHints
    /// Where the function keys are (read from the app's settings)
    @Published private(set) var functionKeyLayout = KeyboardSettings.functionKeyLayout
    /// Whether the conversion candidates are spread over the whole keyboard (opened with the "convert" key while typing)
    @Published private(set) var isCandidatePanelOpen = false
    /// The candidate selected with "convert" / "next candidate"
    @Published private(set) var selectedCandidate: Int?
    /// The text being typed and the range of it to convert (shown above the candidate list)
    @Published private(set) var composingText = ""
    @Published private(set) var targetText = ""

    /// For displaying the key being pressed
    let flick = FlickModel()
    /// English word completion candidates (QWERTY letters; shown only while typing a word)
    @Published private(set) var completions: [String] = []
    /// The English word being typed
    private var englishWord = ""
    private var didInsertSpaceAfterCompletion = false
    /// The emoji name being typed after ":" (nil when not typing one)
    private var emojiQuery: String?
    /// Emoji matching the name, shown in the candidate bar
    private var emojiMatches: [EmojiNames.Entry] = []
    /// The user's own names for emoji
    private var emojiAliases: [EmojiAlias] = []
    /// The symbol just typed whose variants are shown in the candidate bar ("→" offers "←" "↑" "↓"; SymbolVariants)
    private var symbolVariantBase: String?
    private let textChecker = UITextChecker()

    /// Characters shown in the candidate bar. Conversion candidates while composing, otherwise English word completions
    var barItems: [String] {
        isComposing ? candidates.map(\.text) : completions
    }

    func tapBarItem(_ index: Int) {
        KeyboardLog.add(.candidateBar, "候補を選択")
        if isComposing {
            tapCandidate(index)
        } else {
            tapCompletion(index)
        }
    }

    /// The emoji list
    let emoji = EmojiModel()
    @Published private(set) var isEmojiVisible = false
    /// The snippet list shown by long-pressing the globe key
    let snippetMenu = SnippetMenuModel()

    weak var controller: UIInputViewController?

    /// What to use in place of a real text field during tests
    var proxyOverride: (any UITextDocumentProxy)?
    /// For tests: called in place of moving to the next keyboard
    var advanceToNextInputModeOverride: (() -> Void)?

    private var proxy: (any UITextDocumentProxy)? { proxyOverride ?? controller?.textDocumentProxy }
    /// The conversion engine. Loading the dictionary runs, so do not create it until the first input.
    /// Recreating it reloads the dictionary each time and memory grows, so create just one per process and reuse it.
    /// The engine is not thread-safe: every access to it (and to the user dictionary bookkeeping below) happens on
    /// `converterQueue`. Candidate requests run there asynchronously so that typing does not wait for conversion;
    /// everything else uses `converterQueue.sync` from the main thread
    private static var sharedConverter: (any ConversionEngine)?
    /// Which engine was asked for when `sharedConverter` was made, and which one the settings ask for. Accessed only on `converterQueue`
    private static var sharedConverterKind: KeyboardSettings.ConversionEngineKind?
    /// Which engine `sharedConverter` really is: azooKey when the one asked for could not start. Accessed only on `converterQueue`
    private static var runningEngineKind = KeyboardSettings.ConversionEngineKind.azooKey
    private static var engineKind = KeyboardSettings.ConversionEngineKind.azooKey
    private static let converterQueue = DispatchQueue(label: "tech.web-apps.kanaria.converter", qos: .userInitiated)
    /// Whether candidate requests run on `converterQueue` without blocking the main thread.
    /// Unit tests that read `candidates` right after typing turn this off (or call `waitForCandidates()`)
    static var convertsInBackground = true
    private var converterStorage: (any ConversionEngine)? {
        get {
            #if DEBUG
            dispatchPrecondition(condition: .onQueue(Self.converterQueue))
            #endif
            return Self.sharedConverter
        }
        set {
            #if DEBUG
            dispatchPrecondition(condition: .onQueue(Self.converterQueue))
            #endif
            Self.sharedConverter = newValue
        }
    }
    private var converter: any ConversionEngine {
        if let converterStorage {
            return converterStorage
        }
        KeyboardLog.add("変換エンジンの準備を開始")
        let start = Date()
        let (converter, kind) = Self.makeEngine(Self.engineKind)
        KeyboardLog.add("変換エンジン（\(kind.rawValue)）の準備完了（\(Int(Date().timeIntervalSince(start) * 1000))ms）")
        converterStorage = converter
        Self.runningEngineKind = kind
        // The kind asked for (not the one used after a fallback), so the next appearance does not retry Mozc every time
        Self.sharedConverterKind = Self.engineKind
        // A newly created conversion engine does not yet have the user dictionary
        Self.importedUserDictionary = nil
        syncUserDictionaryOnQueue()
        return converter
    }

    /// Makes an engine that Kanaria does not have (set only in Kanaria Dev and tests). nil: it could not start
    static var makeAdditionalEngine: ((KeyboardSettings.ConversionEngineKind) -> (any ConversionEngine)?)?

    /// Create the conversion engine chosen in the settings. If it cannot start (no data in this build), azooKey is used
    private static func makeEngine(_ kind: KeyboardSettings.ConversionEngineKind) -> (any ConversionEngine, KeyboardSettings.ConversionEngineKind) {
        if kind == .mozc {
            if let mozc = MozcEngine(profileDirectory: mozcProfileDirectory, usesToggleTable: KeyboardSettings.mozcToggleTable) {
                return (mozc, .mozc)
            }
            KeyboardLog.add("Mozc を使えなかったので azooKey を使う（データ: \(MozcEngine.dataURL == nil ? "なし" : "あり")）")
        } else if kind == .syrinx {
            if let syrinx = makeAdditionalEngine?(kind) {
                return (syrinx, .syrinx)
            }
            KeyboardLog.add("Syrinx を使えなかったので azooKey を使う")
        }
        return (AzooKeyEngine(learningDirectory: learningDirectory), .azooKey)
    }

    /// Where Mozc keeps what it learned and its user dictionary
    static var mozcProfileDirectory: URL {
        learningDirectory.appendingPathComponent("Mozc", isDirectory: true)
    }

    /// The number of KeyboardState instances currently alive. Incremented in init and decremented in deinit (so logs and tests can check that closed screens are not left behind)
    private(set) static var liveCount = 0

    /// When the keyboard terminates, release everything large (memory is freed even if this state remains held by something)
    func tearDown() {
        let wasComposing = isComposing
        cancelCandidateRequests()
        Self.converterQueue.sync {
            if wasComposing {
                converterStorage?.endComposition()
            } else {
                converterStorage?.saveLearning()
            }
        }
        composing = ComposingBuffer()
        candidates = []
        completions = []
        emoji.releaseCache()
        // Make sure the display model does not stay around holding the key handling (which holds this state)
        flick.reset()
        snippetMenu.hide()
        onHeightChange = nil
        controller = nil
    }

    /// When not composing, release the conversion engine and recreatable caches to free memory
    /// Release the conversion engine only on a low-memory warning (releasing it on every close would make memory grow from recreating it)
    func releaseMemory(reason: String, includingConverter: Bool) {
        if !isEmojiVisible {
            emoji.releaseCache()
        }
        guard !isComposing else { return }
        Self.converterQueue.sync {
            guard converterStorage != nil else { return }
            converterStorage?.saveLearning()
            guard includingConverter else { return }
            converterStorage = nil
            Self.sharedConverterKind = nil
            Self.importedUserDictionary = nil
            KeyboardLog.add("変換エンジンを解放（\(reason)）")
        }
    }
    private var composing = ComposingBuffer()

    /// Hears what is committed and deleted (only in Kanaria Dev and tests)
    static var conversionObserver: (any ConversionObserver)?
    /// For the observer: the number of the composition, and the text before it. The text is read before anything is
    /// shown as composing (afterwards the field mixes the two), and grows with each part committed
    private var compositionNumber = 0
    private var contextBeforeComposition = ""

    private func noteCompositionStart() {
        guard Self.conversionObserver != nil, !isComposing else { return }
        compositionNumber += 1
        contextBeforeComposition = proxy?.documentContextBeforeInput ?? ""
    }

    /// Tell the observer about a commit. Call before `composing` changes
    private func notifyCommit(of text: String, chosen: Int?) {
        guard let observer = Self.conversionObserver, !isSensitiveField else { return }
        let isUpToDate = appliedGeneration == requestedGeneration
        observer.didCommit(ConversionCommit(
            composition: compositionNumber, composing: composing, leftContext: contextBeforeComposition, text: text,
            chosen: chosen, candidates: isUpToDate ? candidates : [], engine: isUpToDate ? candidatesEngine : nil, usesZenzai: usesZenzai
        ))
        contextBeforeComposition += text
    }

    private func notifyDelete(toLineStart: Bool) {
        guard let observer = Self.conversionObserver, !isSensitiveField else { return }
        observer.willDelete(toLineStart: toLineStart, textBefore: proxy?.documentContextBeforeInput ?? "")
    }

    /// Where learning data is saved (the keyboard extension's own area; writable without Full Access)
    static let learningDirectory = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("KanaKanji", isDirectory: true)

    private func reloadTheme() {
        let newTheme = KeyboardSettings.activeTheme
        // The photo is loaded here, not with the state: only a keyboard about to be shown needs it
        if newTheme?.photo == nil {
            if themePhoto != nil { themePhoto = nil }
        } else if newTheme?.photo != theme?.photo || themePhoto == nil {
            themePhoto = newTheme?.photo.flatMap { ThemePhotoStore.url($0) }.flatMap { UIImage(contentsOfFile: $0.path) }
            if themePhoto == nil { KeyboardLog.add("着せ替えの背景の写真を読めない") }
        }
        if newTheme != theme { theme = newTheme }
    }

    /// Each time the keyboard appears, reload the settings changed in the app
    func reloadSettings() {
        refreshClipboard()
        let color = Color(hex: KeyboardSettings.accentColor)
        if color != accent {
            accent = color
        }
        if KeyboardSettings.keyStyle != keyStyle {
            keyStyle = KeyboardSettings.keyStyle
        }
        reloadTheme()
        if KeyboardSettings.qwertyNumberRow != qwertyNumberRow {
            let height = keyboardHeight
            qwertyNumberRow = KeyboardSettings.qwertyNumberRow
            heightMayHaveChanged(from: height)
        }
        if KeyboardSettings.qwertyFlickDigits != qwertyFlickDigits {
            qwertyFlickDigits = KeyboardSettings.qwertyFlickDigits
        }
        if KeyboardSettings.qwertyFlickUppercase != qwertyFlickUppercase {
            qwertyFlickUppercase = KeyboardSettings.qwertyFlickUppercase
        }
        let symbols = KeyboardSettings.symbolLayout
        if symbols != symbolLayout {
            symbolLayout = symbols
        }
        let flicks = KeyboardSettings.flickSymbols
        if flicks != flickSymbols {
            flickSymbols = flicks
        }
        if KeyboardSettings.flickSymbolHints != flickSymbolHints {
            flickSymbolHints = KeyboardSettings.flickSymbolHints
        }
        let functionKeys = KeyboardSettings.functionKeyLayout
        if functionKeys != functionKeyLayout {
            functionKeyLayout = functionKeys
        }
        let alignment = KeyboardSettings.wideAlignment
        if alignment != flickWideAlignment {
            flickWideAlignment = alignment
        }
        let qwertyAlignment = KeyboardSettings.qwertyWideAlignment
        if qwertyAlignment != qwertyWideAlignment {
            qwertyWideAlignment = qwertyAlignment
        }
        let wideWidth = CGFloat(KeyboardSettings.wideWidth)
        if wideWidth != flickWideWidth {
            flickWideWidth = wideWidth
        }
        let qwertyWide = CGFloat(KeyboardSettings.qwertyWideWidth)
        if qwertyWide != qwertyWideWidth {
            qwertyWideWidth = qwertyWide
        }
        let sideGap = CGFloat(KeyboardSettings.sideGap)
        if sideGap != flickSideGap {
            flickSideGap = sideGap
        }
        let qwertyGap = CGFloat(KeyboardSettings.qwertySideGap)
        if qwertyGap != qwertySideGap {
            qwertySideGap = qwertyGap
        }
        let outerAlignment = KeyboardSettings.outerAlignment
        if outerAlignment != flickOuterAlignment {
            flickOuterAlignment = outerAlignment
        }
        let qwertyOuter = KeyboardSettings.qwertyOuterAlignment
        if qwertyOuter != qwertyOuterAlignment {
            qwertyOuterAlignment = qwertyOuter
        }
        let outerWidth = CGFloat(KeyboardSettings.outerWidth)
        if outerWidth != flickOuterWidth {
            flickOuterWidth = outerWidth
        }
        let qwertyWidth = CGFloat(KeyboardSettings.qwertyOuterWidth)
        if qwertyWidth != qwertyOuterWidth {
            qwertyOuterWidth = qwertyWidth
        }
        emojiAliases = EmojiAliasStore.load()
        let dictionary = UserDictionaryStore.load()
        let engine = KeyboardSettings.conversionEngine
        let composing = isComposing
        Self.converterQueue.sync {
            // A different engine was chosen: drop the current one (when not composing); the chosen one is made on the next input
            Self.engineKind = engine
            if let current = Self.sharedConverterKind, current != engine, !composing {
                converterStorage?.saveLearning()
                converterStorage = nil
                Self.sharedConverterKind = nil
                Self.importedUserDictionary = nil
                KeyboardLog.add("変換エンジンを切り替える（\(current.rawValue) → \(engine.rawValue)）")
            }
        }
        let toggleTable = KeyboardSettings.mozcToggleTable
        Self.converterQueue.sync {
            // Mozc's toggle table setting applies from the next reading (it does not need a new engine)
            if !composing, let mozc = converterStorage as? MozcEngine {
                mozc.usesToggleTable = toggleTable
            }
        }
        Self.converterQueue.sync {
            Self.userDictionary = dictionary
            syncUserDictionaryOnQueue()
        }
        resetLearningIfRequested()
        transferLearningIfRequested()
        offersHalfWidthKatakana = KeyboardSettings.halfWidthKatakana
        let zenzai = KeyboardSettings.zenzaiEnabled
        if zenzai != usesZenzai {
            usesZenzai = zenzai
            if zenzai, ZenzaiModel.url == nil {
                KeyboardLog.add("Zenzai がオンだが、このビルドにはモデルが入っていない")
            }
        }
    }

    /// Whether Zenzai is turned on in the app (read each time the keyboard appears)
    private var usesZenzai = false
    /// Whether half-width katakana is offered among the candidates (read each time the keyboard appears)
    private var offersHalfWidthKatakana = KeyboardSettings.halfWidthKatakana

    // MARK: - User dictionary

    /// Words registered in the app (reloaded each time the keyboard appears). Accessed only on `converterQueue`
    private static var userDictionary: [UserDictionaryEntry] = []
    /// What iOS gives as its "user dictionary" (text replacements), as (input, word) pairs. Requested each time the keyboard appears.
    /// Accessed only on `converterQueue`
    private static var systemLexicon: [(input: String, word: String)] = []
    /// The words already put into the current conversion engine, as "reading<TAB>word" (not re-added if unchanged).
    /// Accessed only on `converterQueue`
    private static var importedUserDictionary: [String]?
    /// The words among them to keep out of the candidates. Accessed only on `converterQueue`
    private static var suppressedWords = SuppressedWords()

    /// Set the words iOS gave (requestSupplementaryLexicon) and put them into the conversion engine with the app's words
    func setSystemLexicon(_ pairs: [(input: String, word: String)]) {
        let hasFullAccess = hasFullAccessOverride ?? (controller?.hasFullAccess == true)
        Self.converterQueue.async { [weak self] in
            Self.systemLexicon = pairs
            // For the app's list of words. Without Full Access the keyboard cannot write to the App Group
            if hasFullAccess {
                SystemUserDictionaryStore.save(UserDictionary.systemEntries(pairs))
            }
            self?.syncUserDictionaryOnQueue()
        }
    }

    /// The app's words, followed by the words from iOS that can be candidates and are not already among them
    static func combinedUserDictionary(app: [UserDictionaryEntry], system: [(input: String, word: String)]) -> [UserDictionaryEntry] {
        app + UserDictionary.systemEntries(system, excluding: app)
    }

    /// Put the registered words into the conversion engine. If the engine has not been created yet, they are put in when it is created
    /// (the dictionary is not loaded just for the user dictionary). Call on `converterQueue`
    private func syncUserDictionaryOnQueue() {
        guard let converter = converterStorage else { return }
        let entries = Self.combinedUserDictionary(app: Self.userDictionary, system: Self.systemLexicon)
        let keys = entries.map { "\($0.reading)\t\($0.word)\t\($0.partOfSpeech.rawValue)" }
        guard Self.importedUserDictionary != keys else { return }
        converter.setUserDictionary(entries)
        Self.suppressedWords = SuppressedWords(entries)
        Self.importedUserDictionary = keys
        KeyboardLog.add("ユーザー辞書を読み込んだ（Kanaria \(Self.userDictionary.count)語、iOS \(entries.count - Self.userDictionary.count)語）")
    }

    // MARK: - Clearing learning

    /// If "Clear learning" was pressed in the app, clear the learning (checked each time the keyboard appears, when not composing)
    private func resetLearningIfRequested() {
        let defaults = UserDefaults.standard
        let handled = defaults.double(forKey: LearningReset.handledKey)
        let requested = LearningReset.requestedAt
        guard LearningReset.shouldReset(requested: requested, handled: handled > 0 ? handled : nil, isComposing: isComposing),
              let requested
        else { return }
        // If the conversion engine keeps what it learned, it writes it back to the file later, so clear inside the engine too.
        // Remove the files on the converter queue as well, so a learning write from the engine cannot run in between
        let removal = Self.converterQueue.sync { () -> Result<Int, Error> in
            converterStorage?.resetLearning()
            // Mozc's learning is in its own folder. Remove it only when Mozc is not running (a running Mozc cleared it above)
            if !(converterStorage is MozcEngine) {
                try? FileManager.default.removeItem(at: Self.mozcProfileDirectory)
            }
            return Result { try LearningReset.removeLearningFiles(in: Self.learningDirectory) }
        }
        do {
            let removed = try removal.get()
            KeyboardLog.add("変換の学習を消した（ファイル \(removed)個）")
            learningTransferHandler?.forgetKept()
        } catch {
            // If clearing failed, try again the next time the keyboard appears. If it keeps failing, give up after a fixed number of attempts
            let attempts = defaults.integer(forKey: LearningReset.attemptsKey) + 1
            defaults.set(attempts, forKey: LearningReset.attemptsKey)
            let code = (error as NSError).code
            guard attempts >= LearningReset.maxAttempts else {
                KeyboardLog.add("変換の学習を消せなかった（\(code)）。次にキーボードが出たときにもう一度試す")
                return
            }
            KeyboardLog.add("変換の学習を消せなかった（\(code)）。\(attempts)回試したのであきらめる")
        }
        defaults.set(requested, forKey: LearningReset.handledKey)
        defaults.set(0, forKey: LearningReset.attemptsKey)
        LearningReset.markDone(requested)
    }

    // MARK: - Carrying learning to and from Kanaria Dev

    /// Where the requests come from during tests
    var learningTransferOverride: LearningTransfer?

    private var learningTransferHandler: LearningTransferHandler? {
        (learningTransferOverride ?? LearningTransfer.own).map {
            LearningTransferHandler(
                transfer: $0, learningDirectory: Self.learningDirectory, localDefaults: .standard,
                vendorID: UIDevice.current.identifierForVendor?.uuidString
            )
        }
    }

    /// If Kanaria Dev asked for the learning to be copied out or replaced, do it (checked each time the keyboard appears, when not composing)
    private func transferLearningIfRequested() {
        guard !isComposing, let handler = learningTransferHandler, let request = handler.pending else { return }
        let hasFullAccess = hasFullAccessOverride ?? (controller?.hasFullAccess == true)
        let outcome = Self.converterQueue.sync {
            // Release the engine: it writes what it has learned, and reads the files again when it is next made
            converterStorage?.saveLearning()
            converterStorage = nil
            Self.sharedConverterKind = nil
            Self.importedUserDictionary = nil
            return handler.perform(request, hasFullAccess: hasFullAccess)
        }
        switch outcome {
        case .done(.copyOut): KeyboardLog.add("変換の学習の写しを、アプリと共有する場所に置いた")
        case .done(.replace): KeyboardLog.add("変換の学習を、受け取った写しに入れ替えた（元の学習は控えた）")
        case .done(.putBack): KeyboardLog.add("変換の学習を、入れ替える前に戻した")
        case .waiting: KeyboardLog.add("変換の学習の写しを頼まれているが、フルアクセスがオフなので置けない")
        case .failed(let givenUp): KeyboardLog.add("変換の学習のコピー（\(request.action.rawValue)）に失敗した\(givenUp ? "ので、あきらめる" : "。次にキーボードが出たときにもう一度試す")")
        }
    }

    // MARK: - Typing sounds

    /// The same system sounds as the standard iOS keyboard
    enum KeySound: SystemSoundID {
        /// Character keys
        case input = 1104
        /// Delete key
        case delete = 1155
        /// Function keys such as space, return, and switch
        case function = 1156
    }

    /// Play a typing sound. A keyboard extension can play it only when "Allow Full Access" is on
    func playSound(_ sound: KeySound) {
        // Every key press passes here: pressing another key withdraws the paste confirmation
        cancelClipboardConfirmation()
        guard controller?.hasFullAccess == true else { return }
        AudioServicesPlaySystemSound(sound.rawValue)
    }

    // MARK: - Input from keys

    /// Characters subject to conversion, such as kana and punctuation
    func inputKana(_ text: String) {
        playSound(.input)
        resetCompletion()
        reconcileCompositionWithField()
        noteCompositionStart()
        composing.insert(text)
        refresh()
    }

    /// Characters entered as is, such as digits and symbols
    func inputDirect(_ text: String) {
        playSound(.input)
        resetCompletion(keepsEmojiQuery: true)
        commitAsIs()
        proxy?.insertText(text)
        trackEmojiName(text)
        if emojiQuery != nil || !emojiMatches.isEmpty {
            updateCompletions()
        } else {
            showSymbolVariants(of: text)
        }
    }

    /// Offer the variants of the symbol just typed in the candidate bar (nothing if it has none)
    private func showSymbolVariants(of symbol: String) {
        guard let variants = SymbolVariants.variants(of: symbol) else { return }
        symbolVariantBase = symbol
        completions = variants
    }

    /// Flick letter keys. Uppercase while shifted is already applied on the key side, so enter it as is and reset the shift
    func inputFlickEnglish(_ text: String) {
        inputDirect(text)
        if shift == .once {
            shift = .off
        }
    }

    /// Enter a snippet. If composing, commit as hiragana first and then enter it
    // MARK: - Clipboard

    /// Whether the clipboard has text and it is readable (Full Access is on).
    /// Reading the contents can make iOS show a confirmation, so here we only check "whether there is text"
    @Published private(set) var canInsertClipboard = false

    /// What decides whether Full Access is on during tests
    var hasFullAccessOverride: Bool?

    func refreshClipboard() {
        let hasFullAccess = hasFullAccessOverride ?? (controller?.hasFullAccess == true)
        let available = hasFullAccess && UIPasteboard.general.hasStrings
        if available != canInsertClipboard {
            canInsertClipboard = available
        }
    }

    /// Above this many characters, ask before entering the clipboard's text.
    /// A long log left in the clipboard is tedious to delete when the button is pressed by mistake
    static let clipboardConfirmationThreshold = 512

    /// Text waiting for the user to confirm entering it (the candidate strip shows "入力する" and "やめる" meanwhile)
    @Published private(set) var pendingClipboard: String?

    /// Enter the clipboard's text as if typed with the keys (it goes in even in fields that do not allow pasting).
    /// Text longer than clipboardConfirmationThreshold is held until confirmClipboard()
    func insertClipboard() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else {
            refreshClipboard()
            return
        }
        if text.count > Self.clipboardConfirmationThreshold {
            playSound(.function)
            pendingClipboard = text
            KeyboardLog.add("クリップボード: \(text.count)文字あるので、入力する前に確かめる")
            return
        }
        enterClipboardText(text)
    }

    /// Enter the text held by insertClipboard()
    func confirmClipboard() {
        guard let text = pendingClipboard else { return }
        enterClipboardText(text)
    }

    /// Drop the text held by insertClipboard() without entering it
    func cancelClipboardConfirmation() {
        if pendingClipboard != nil {
            pendingClipboard = nil
        }
    }

    private func enterClipboardText(_ text: String) {
        playSound(.input)
        resetCompletion()
        commitAsIs()
        proxy?.insertText(text)
    }

    func insertSnippet(_ snippet: Snippet) {
        playSound(.input)
        resetCompletion()
        commitAsIs()
        proxy?.insertText(snippet.text)
    }

    // MARK: - Syntax keys (Markdown and others; SyntaxProfile.swift)

    /// The profile the focused text field asks for through its textContentType (nil: no syntax keys).
    /// There is no switch in the keyboard or the app: the row appears only in fields that ask for it
    @Published private(set) var syntaxProfile: SyntaxProfile?
    /// The keys of the row, with the profile's bases applied
    @Published private(set) var syntaxKeys: [SyntaxKey] = []

    /// Whether the syntax row is on screen
    var showsSyntaxRow: Bool { syntaxProfile != nil }

    /// Whether the QWERTY number row is on screen. It stays while the numbers/symbols page is open,
    /// so that "123" does not change the keyboard's height (the four rows of that page grow to fill it)
    var showsNumberRow: Bool { qwertyNumberRow && layout == .qwerty }

    /// The keyboard's height with or without the syntax row and the QWERTY number row
    var keyboardHeight: CGFloat {
        KeyboardView.height(showsSyntaxRow: showsSyntaxRow, showsNumberRow: showsNumberRow)
    }
    /// Tells the keyboard's screen its new height (the controller sets its height constraint)
    var onHeightChange: ((CGFloat) -> Void)?

    /// After something that can change the height (syntax row, layout, number row setting), tell the screen if it did
    private func heightMayHaveChanged(from old: CGFloat) {
        let height = keyboardHeight
        guard height != old else { return }
        snippetMenu.keyboardHeight = height
        onHeightChange?(height)
    }

    /// Show the syntax keys the text field asks for (on appearance and when the field changes)
    func prepareSyntax(for contentType: String?) {
        let profile = SyntaxProfiles.profile(forContentType: contentType)
        guard profile != syntaxProfile else { return }
        let height = keyboardHeight
        syntaxProfile = profile
        syntaxKeys = profile.map { SyntaxProfiles.keys(for: $0.id) } ?? []
        heightMayHaveChanged(from: height)
        KeyboardLog.add("記法キー: \(profile?.title ?? "なし")")
    }

    /// A syntax key was entered. Commit any composing text first, as with snippets
    func inputSyntax(_ action: SyntaxAction) {
        playSound(.input)
        resetCompletion()
        let wasComposing = isComposing
        commitAsIs()
        if case .template(let template) = action {
            guard let proxy else { return }
            let insertion = SyntaxEditor.expand(template, selection: proxy.selectedText)
            proxy.insertText(insertion.text)
            if insertion.cursorOffset != 0 {
                proxy.adjustTextPosition(byCharacterOffset: insertion.cursorOffset)
            }
            return
        }
        if wasComposing {
            // Let the committed text reach the text field before reading the line
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                self?.editLinePrefix(action)
            }
        } else {
            editLinePrefix(action)
        }
    }

    /// Change the prefix of the cursor's line. iOS only lets us move the cursor, delete backward and insert, so move to just
    /// after the old prefix, replace it, and move back
    private func editLinePrefix(_ action: SyntaxAction) {
        guard let proxy else { return }
        let before = (proxy.documentContextBeforeInput ?? "").split(separator: "\n", omittingEmptySubsequences: false).last ?? ""
        let after = (proxy.documentContextAfterInput ?? "").split(separator: "\n", omittingEmptySubsequences: false).first ?? ""
        guard let edit = SyntaxEditor.lineEdit(action, before: String(before), after: String(after)) else { return }
        let replace = { [weak self] in
            guard let proxy = self?.proxy else { return }
            for _ in 0..<edit.deleteCount {
                proxy.deleteBackward()
            }
            proxy.insertText(edit.insert)
            if edit.moveAfter != 0 {
                proxy.adjustTextPosition(byCharacterOffset: edit.moveAfter)
            }
        }
        if edit.moveBefore == 0 {
            replace()
        } else {
            proxy.adjustTextPosition(byCharacterOffset: edit.moveBefore)
            // Wait a little for the cursor movement to be reflected (as deleteToLineEnd does)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: replace)
        }
    }

    /// The next tab when the switch key is pressed.
    /// Flick goes Japanese → English → Numbers → Japanese; QWERTY has no Japanese, so it is English ⇄ Numbers
    var nextTab: Tab {
        switch tab {
        case .kana: .english
        case .english: .number
        case .number: layout == .flick ? .kana : .english
        }
    }

    func switchTab() {
        playSound(.function)
        // Pages move back and forth between ":" and the name, so keep the emoji name input going
        resetCompletion(keepsEmojiQuery: true)
        commitAsIs()
        tab = nextTab
        shift = .off
        symbolPage = 0
    }

    // MARK: - The kind of text field

    /// What the focused text field expects, from its keyboard type
    enum FieldKind: Equatable {
        /// Anything (Japanese included)
        case any
        /// Letters and symbols only (URL, email address, ASCII): Japanese cannot be typed there
        case ascii
        /// Digits
        case number
    }

    static func fieldKind(for keyboardType: UIKeyboardType) -> FieldKind {
        switch keyboardType {
        case .URL, .emailAddress, .asciiCapable, .twitter:
            .ascii
        case .numberPad, .decimalPad, .phonePad, .asciiCapableNumberPad, .numbersAndPunctuation:
            .number
        default:
            .any
        }
    }

    /// The kind of the field the keyboard was last prepared for (nil before the first)
    private(set) var fieldKind: FieldKind?

    /// Choose the starting layout for the focused field. ASCII fields open in QWERTY letters and digit fields on the
    /// number tab, without changing the layout the user chose (kept for ordinary fields). In an ordinary field the
    /// keyboard is left as it was, unless it was switched for one of those fields
    func prepare(for keyboardType: UIKeyboardType) {
        let kind = Self.fieldKind(for: keyboardType)
        guard kind != fieldKind else { return }
        let previous = fieldKind
        fieldKind = kind
        let saved = Layout(rawValue: UserDefaults.standard.string(forKey: Self.layoutKey) ?? "") ?? .flick
        switch kind {
        case .ascii:
            setLayout(.qwerty, tab: .english)
        case .number:
            setLayout(layout, tab: .number)
        case .any:
            // Back from an ASCII or digit field: return to the layout the user chose
            guard previous != nil else { return }
            setLayout(saved, tab: saved == .flick ? .kana : .english)
        }
        KeyboardLog.add("入力欄に合わせて切り替え（\(layout == .flick ? "フリック" : "QWERTY")、\(tab)）")
    }

    private func setLayout(_ layout: Layout, tab: Tab) {
        guard layout != self.layout || tab != self.tab else { return }
        resetCompletion()
        let height = keyboardHeight
        self.layout = layout
        self.tab = tab
        shift = .off
        symbolPage = 0
        heightMayHaveChanged(from: height)
    }

    /// Switch between flick and QWERTY
    ///
    /// Where iOS shows no globe of its own below the keyboard (`needsGlobeKey`), this is also the way to the other
    /// keyboards (App Review 4.4.1): flick → QWERTY → the next keyboard, like iOS's kana → English → next.
    /// Coming back, Kanaria starts in flick
    func toggleLayout() {
        playSound(.function)
        resetCompletion()
        commitAsIs()
        if needsGlobeKey, layout == .qwerty {
            setLayout(.flick, tab: .kana)
            UserDefaults.standard.set(Layout.flick.rawValue, forKey: Self.layoutKey)
            if let advanceToNextInputModeOverride {
                advanceToNextInputModeOverride()
            } else {
                controller?.advanceToNextInputMode()
            }
            return
        }
        let height = keyboardHeight
        layout = layout == .flick ? .qwerty : .flick
        // QWERTY starts with English, flick starts with Japanese
        tab = layout == .flick ? .kana : .english
        shift = .off
        symbolPage = 0
        UserDefaults.standard.set(layout.rawValue, forKey: Self.layoutKey)
        heightMayHaveChanged(from: height)
    }

    // MARK: - Emoji

    func openEmoji() {
        playSound(.function)
        resetCompletion()
        commitAsIs()
        emoji.open()
        isEmojiVisible = true
    }

    func closeEmoji() {
        playSound(.function)
        isEmojiVisible = false
    }

    func inputEmoji(_ text: String) {
        playSound(.input)
        resetCompletion()
        proxy?.insertText(text)
        emoji.record(text)
    }

    // MARK: - QWERTY

    /// QWERTY letter keys. Enter the typed character as is
    func inputQwerty(_ key: String) {
        let text = shift == .off ? key : key.uppercased()
        let word = englishWord
        // If punctuation is typed right after a space inserted by completion, remove the space (do not produce "word .")
        if didInsertSpaceAfterCompletion, ".,?!:;".contains(key), textBeforeCursorEnds(with: " ") {
            proxy?.deleteBackward()
        }
        inputDirect(text)
        if tab == .english, key.first?.isLetter == true {
            englishWord = word + text
            updateCompletions()
        }
        if shift == .once {
            shift = .off
        }
    }

    // MARK: - English word completion (QWERTY letters)

    /// When a completion candidate is tapped. Replace the word being typed with the candidate and insert a space
    func tapCompletion(_ index: Int) {
        guard completions.indices.contains(index) else { return }
        playSound(.function)
        if let base = symbolVariantBase {
            guard textBeforeCursorEnds(with: base) else {
                KeyboardLog.add("記号の候補のタップを無視（カーソルの前の文字が、打った記号と違う）")
                resetCompletion()
                return
            }
            // Replace the symbol just typed. Choosing settles it, like choosing a conversion candidate, so the bar closes
            let symbol = completions[index]
            proxy?.deleteBackward()
            proxy?.insertText(symbol)
            resetCompletion()
            return
        }
        if emojiMatches.indices.contains(index), let query = emojiQuery {
            guard textBeforeCursorEnds(with: ":" + query) else {
                dropStaleCompletion()
                return
            }
            // Replace ":name" with the emoji
            let emoji = emojiMatches[index].emoji
            for _ in 0..<(query.count + 1) {
                proxy?.deleteBackward()
            }
            proxy?.insertText(emoji)
            self.emoji.record(emoji)
            resetCompletion()
            return
        }
        guard textBeforeCursorEnds(with: englishWord) else {
            dropStaleCompletion()
            return
        }
        let completion = completions[index]
        for _ in 0..<englishWord.count {
            proxy?.deleteBackward()
        }
        proxy?.insertText(completion + " ")
        resetCompletion()
        didInsertSpaceAfterCompletion = true
    }

    /// Whether the text just before the cursor is still what the keyboard typed there.
    /// The word being typed is counted from the keys, so it goes stale when the cursor is moved by tapping in the text
    /// field (or the app rewrites the text): replacing it then would delete other text. Compared case-insensitively,
    /// since a field may capitalize what was typed. When iOS gives no text at all, it cannot be checked and is trusted
    private func textBeforeCursorEnds(with suffix: String) -> Bool {
        guard let before = proxy?.documentContextBeforeInput else { return true }
        return before.lowercased().hasSuffix(suffix.lowercased())
    }

    /// The completions on screen no longer match the text before the cursor: drop them without touching the text,
    /// and read the word at the cursor again
    private func dropStaleCompletion() {
        KeyboardLog.add("補完のタップを無視（カーソルの前の文字が、打った文字と違う）")
        resetCompletion()
        if layout == .qwerty, tab == .english {
            reloadEnglishWord()
        }
    }

    private func resetCompletion(keepsEmojiQuery: Bool = false) {
        if !keepsEmojiQuery {
            emojiQuery = nil
            emojiMatches = []
        }
        englishWord = ""
        didInsertSpaceAfterCompletion = false
        symbolVariantBase = nil
        if !completions.isEmpty {
            completions = []
        }
    }

    /// From the iOS dictionary, get the possible continuations of the word being typed and candidate corrections for misspellings
    private func updateCompletions() {
        // While typing ":name", show emoji matching the name
        if let query = emojiQuery, query.count >= 2 {
            emojiMatches = EmojiNames.search(query, aliases: emojiAliases, limit: 40)
                .filter { EmojiModel.isSupported($0.emoji) }
                .prefix(20)
                .map { $0 }
            completions = emojiMatches.map { "\($0.emoji) \($0.name)" }
            return
        }
        emojiMatches = []
        guard !englishWord.isEmpty else {
            completions = []
            return
        }
        let word = englishWord
        let range = NSRange(location: 0, length: (word as NSString).length)
        var results = textChecker.completions(forPartialWordRange: range, in: word, language: "en_US") ?? []
        let misspelled = textChecker.rangeOfMisspelledWord(
            in: word, range: range, startingAt: 0, wrap: false, language: "en_US"
        )
        if misspelled.location != NSNotFound {
            results += textChecker.guesses(forWordRange: range, in: word, language: "en_US") ?? []
        }
        // Match the capitalization of the typed characters
        let isAllUppercase = word.count > 1 && word == word.uppercased()
        let isCapitalized = word.first?.isUppercase == true
        var seen = Set<String>()
        completions = results
            .map { isAllUppercase ? $0.uppercased() : isCapitalized ? $0.prefix(1).uppercased() + $0.dropFirst() : $0 }
            .filter { $0 != word && seen.insert($0).inserted }
            .prefix(12)
            .map { String($0) }
    }

    // MARK: - Emoji name input (:thinking_face:)

    /// Remember the characters typed after ":" so the candidate bar can show emoji matching the name.
    /// Conversion happens only by tapping a candidate, and the closing ":" does not convert
    private func trackEmojiName(_ text: String) {
        if text == ":" {
            // A ":" after a name is the close, so it ends. Otherwise it is the start of a name
            emojiQuery = (emojiQuery ?? "").isEmpty ? "" : nil
            return
        }
        guard let query = emojiQuery else { return }
        let lowered = text.lowercased()
        let isNameCharacter = lowered.count == 1 && lowered.unicodeScalars.allSatisfy(EmojiAliases.isNameCharacter)
        // Do not offer candidates for times like "12:30", so names starting with a digit are excluded
        let startsWithDigit = query.isEmpty && lowered.first?.isNumber == true
        emojiQuery = isNameCharacter && !startsWithDigit ? query + lowered : nil
    }

    /// Re-read the run of letters just before the cursor as the word being typed
    private func reloadEnglishWord() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self, !self.isComposing, self.layout == .qwerty, self.tab == .english,
                  let before = self.proxy?.documentContextBeforeInput
            else { return }
            let letters = before.reversed().prefix { $0.isASCII && $0.isLetter }
            self.englishWord = String(letters.reversed())
            self.updateCompletions()
        }
    }

    /// No shift → capitalize only the next character → stay capitalized → no shift
    func toggleShift() {
        playSound(.function)
        switch shift {
        case .off: shift = .once
        case .once: shift = .locked
        case .locked: shift = .off
        }
    }

    func toggleSymbolPage() {
        playSound(.function)
        symbolPage = symbolPage == 0 ? 1 : 0
    }

    /// Cycle the previous character in the order "small → dakuten → handakuten"
    func modifyLastCharacter() {
        playSound(.input)
        reconcileCompositionWithField()
        guard isComposing,
              let last = composing.textBeforeCursor.last,
              let next = KanaTable.nextVariant(of: last)
        else { return }
        composing.deleteBackward()
        composing.insert(String(next))
        refresh()
    }

    func delete() {
        playSound(.delete)
        reconcileCompositionWithField()
        guard isComposing else {
            notifyDelete(toLineStart: false)
            proxy?.deleteBackward()
            didInsertSpaceAfterCompletion = false
            if symbolVariantBase != nil {
                // The symbol is gone, so its variants are too
                symbolVariantBase = nil
                completions = []
            }
            if let query = emojiQuery {
                // Back the name up by one character. If the ":" is deleted too, stop the name input
                emojiQuery = query.isEmpty ? nil : String(query.dropLast())
                updateCompletions()
            }
            if layout == .qwerty, tab == .english {
                if englishWord.isEmpty {
                    // We have lost track of the word being typed, so re-read it from the text field
                    reloadEnglishWord()
                } else {
                    englishWord.removeLast()
                    updateCompletions()
                }
            }
            return
        }
        composing.deleteBackward()
        if composing.isEmpty {
            showMarkedText("")
            proxy?.unmarkText()
            finishComposition()
        } else {
            refresh()
        }
    }

    /// Delete from the cursor to the start of the line. While composing, delete all the text being composed.
    /// If already at the start of the line, delete the previous newline like the normal delete key (as deleteToLineEnd does at the end)
    func deleteToLineStart() {
        playSound(.delete)
        resetCompletion()
        if isComposing {
            showMarkedText("")
            proxy?.unmarkText()
            finishComposition()
            return
        }
        if let proxy, let before = proxy.documentContextBeforeInput, before.last == "\n" {
            notifyDelete(toLineStart: false)
            proxy.deleteBackward()
            return
        }
        notifyDelete(toLineStart: true)
        deleteBackwardToLineStart(remainingPasses: 20, previous: nil)
    }

    /// iOS only tells us the text near the cursor at a time, so delete bit by bit until the start of the line is reached
    private func deleteBackwardToLineStart(remainingPasses: Int, previous: String?) {
        guard remainingPasses > 0, let proxy, let before = proxy.documentContextBeforeInput else { return }
        if before == previous {
            // The previous deletion has not been reflected yet. Wait a bit more so as not to delete too much
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                self?.deleteBackwardToLineStart(remainingPasses: remainingPasses - 1, previous: previous)
            }
            return
        }
        let line = before.split(separator: "\n", omittingEmptySubsequences: false).last ?? ""
        guard !line.isEmpty else { return }
        for _ in 0..<line.count {
            proxy.deleteBackward()
        }
        // If there was no newline in the visible range, we may still be mid-line, so check further
        if line.count == before.count {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                self?.deleteBackwardToLineStart(remainingPasses: remainingPasses - 1, previous: before)
            }
        }
    }

    /// Delete from the cursor to the end of the line. If already at the end of the line, delete the next newline
    func deleteToLineEnd() {
        playSound(.delete)
        resetCompletion()
        guard !isComposing, let proxy, let after = proxy.documentContextAfterInput, !after.isEmpty else { return }
        let line = after.split(separator: "\n", omittingEmptySubsequences: false).first ?? ""
        let target = line.isEmpty ? "\n" : String(line)
        // There is only an API for deleting backward, so move the cursor forward and then delete
        proxy.adjustTextPosition(byCharacterOffset: target.utf16.count)
        let count = target.count
        // Wait a little for the cursor movement to be reflected
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let proxy = self?.proxy else { return }
            for _ in 0..<count {
                proxy.deleteBackward()
            }
        }
    }

    /// Insert a space. If composing, commit as hiragana first and then insert it
    /// While composing it is "convert" (open the candidate list and select the next candidate), otherwise a space
    func space() {
        playSound(.function)
        resetCompletion()
        if isComposing {
            // Show the candidates for the current text before opening the list. Arriving while the list is open
            // would select the first one already, and selecting the next would then skip it
            waitForCandidates()
            isCandidatePanelOpen = true
            selectNextCandidate()
            return
        }
        proxy?.insertText(" ")
    }

    /// In the candidate list, select the next candidate
    func nextCandidate() {
        playSound(.function)
        selectNextCandidate()
    }

    private func selectNextCandidate() {
        // The selection must match what is being typed now, so wait for a candidate request still running
        waitForCandidates()
        guard !candidates.isEmpty else { return }
        selectedCandidate = ((selectedCandidate ?? -1) + 1) % candidates.count
        showSelectedCandidate()
    }

    /// Close the candidate list and go back to the keys (the text being composed stays as is)
    func closeCandidatePanel() {
        playSound(.function)
        isCandidatePanelOpen = false
        selectedCandidate = nil
        refresh()
    }

    /// Show the selected candidate followed by the remaining hiragana not covered by it as the unconfirmed text
    private func showSelectedCandidate() {
        guard let index = selectedCandidate, candidates.indices.contains(index) else { return }
        let text: String = candidates[index].text + composing.text.dropFirst(candidates[index].coveredCount)
        proxy?.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0))
    }

    /// While composing it is "commit", otherwise a newline
    func enter() {
        playSound(.function)
        resetCompletion()
        guard isComposing else {
            proxy?.insertText("\n")
            return
        }
        waitForCandidates()
        if let selectedCandidate {
            // Commit with the selected candidate. If something remains, continue converting it in the candidate list
            choose(selectedCandidate)
        } else {
            commitAsIs()
        }
    }

    /// Move the cursor. While composing, shrink or extend the range to convert (from the start to the cursor)
    func moveCursor(_ offset: Int) {
        playSound(.function)
        resetCompletion()
        guard isComposing else {
            proxy?.adjustTextPosition(byCharacterOffset: offset)
            return
        }
        let moved = composing.moveCursor(by: offset)
        if composing.isAtStart {
            // Do not shrink until the range becomes empty
            composing.moveCursor(by: -moved)
            return
        }
        if moved != 0 {
            refresh()
        }
    }

    func dismissKeyboard() {
        playSound(.function)
        resetCompletion()
        commitAsIs()
        controller?.dismissKeyboard()
    }

    // MARK: - Commit

    /// Tap a candidate to commit
    func tapCandidate(_ index: Int) {
        playSound(.function)
        choose(index)
    }

    /// Whether this is a field whose contents should not be kept in learning
    private var isSensitiveField: Bool {
        guard let type = proxy?.textContentType ?? nil else { return false }
        let sensitive: [UITextContentType] = [.password, .newPassword, .oneTimeCode, .creditCardNumber, .username]
        return sensitive.contains(type)
    }

    private func choose(_ index: Int) {
        guard candidates.indices.contains(index) else { return }
        var candidate = candidates[index]
        var index = index
        if appliedGeneration < requestedGeneration {
            // The candidates on screen are for an earlier state of the text (a request for what was typed since is still
            // running), so how much of the reading they cover may not match any more. Wait for the new candidates and
            // choose the one with the same text as the one tapped. If it is gone, ignore the tap (the new list is now on screen)
            let tapped = candidate.text
            waitForCandidates()
            if candidates.indices.contains(index), candidates[index].text == tapped {
                candidate = candidates[index]
            } else if let same = candidates.firstIndex(where: { $0.text == tapped }) {
                candidate = candidates[same]
                index = same
            } else {
                KeyboardLog.add(.candidateBar, "候補のタップを無視（入力が変わって、その候補がなくなった）")
                return
            }
        }
        commitMarkedText(as: candidate.text)
        notifyCommit(of: candidate.text, chosen: index)
        // Conversions chosen in fields such as passwords and card numbers are not kept in learning (so they do not show up later as predictions)
        let learns = !isSensitiveField
        Self.converterQueue.sync {
            converter.commit(candidate, learns: learns)
        }
        composing.removePrefix(candidate.coveredCount)
        if composing.isEmpty {
            finishComposition()
        } else {
            // If the candidate covered only part of the input, continue converting the rest
            refresh()
        }
    }

    /// While composing, if the app emptied the text field (for example, sent without committing in LINE),
    /// discard the composing text. If we did not, the already-sent text would be entered again the next time something is typed
    func handleExternalTextChange() {
        refreshClipboard()
        #if DEBUG
        probeField("textDidChange")
        #endif
        guard isComposing else { return }
        let observation = observeField()
        switch ExternalTextChange.decide(observation) {
        case .keep:
            followCursorInComposingText()
        case .discard:
            discardComposition(observation, note: "")
        case .recheck:
            // The text before and after looks empty, but the field has text (the app is in the middle of rewriting it, for example Firefox's address bar completion).
            // Discarding here would erase the text being typed. Wait a moment, look again, then decide
            KeyboardLog.add("入力欄の変化: \(observation.summary) → はっきりしないので、入力中の文字は残して少しあとで見直す")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self, self.isComposing else { return }
                let again = self.observeField()
                if ExternalTextChange.decide(again) == .discard {
                    self.discardComposition(again, note: "（見直したあと）")
                } else {
                    KeyboardLog.add("入力欄の変化: \(again.summary) → 見直しても空ではないので、入力中の文字を残した")
                }
            }
        }
    }

    /// Before a key changes the composing text: if the app emptied the field and iOS did not tell us
    /// (or the field still looked non-empty when it did), discard the composing text now.
    /// Otherwise the next key would put the old composing text back into the field together with the new character
    private func reconcileCompositionWithField() {
        guard isComposing else { return }
        #if DEBUG
        probeField("キー")
        #endif
        let observation = observeField()
        if ExternalTextChange.decide(observation) == .discard {
            discardComposition(observation, note: "（キーを押したときに気づいた）")
        } else {
            followCursorInComposingText()
        }
    }

    /// When the user tapped inside the composing text, the field's cursor is there but ours is not:
    /// move ours to the same place, so the next character goes where the cursor is shown (not to the end).
    /// From there it behaves like the cursor keys: the part before the cursor is the range to convert
    private func followCursorInComposingText() {
        guard isComposing else { return }
        let current = composing.cursor
        let before = proxy?.documentContextBeforeInput ?? ""
        let after = proxy?.documentContextAfterInput ?? ""
        let selected = proxy?.selectedText ?? ""
        noteFieldAroundComposingText(before: before, after: after, selected: selected, current: current)
        guard selectedCandidate == nil, selected.isEmpty else { return }
        guard let position = ComposingCursor.tappedPosition(
            in: composing.text, before: before, after: after, current: current
        ) else { return }
        guard composing.moveCursor(by: position - current) != 0 else { return }
        KeyboardLog.add("入力中の文字の中をタップされたので、カーソルを合わせた（\(current)文字目 → \(position)文字目）")
        refresh()
    }

    /// The last way the field differed from our composing text that was written to the log (nil: it agreed)
    private var notedFieldDifference: String?

    /// Write to the log how the text around the field's cursor lines up with the composing text, when it is not
    /// "everything before the cursor, nothing selected" (lengths only, never the text). Only when the way it differs
    /// changes, so ordinary typing adds no lines
    private func noteFieldAroundComposingText(before: String, after: String, selected: String, current: Int) {
        let characters = Array(composing.text)
        let count = characters.count
        let head = (0...count).last { before.hasSuffix(String(characters[..<$0])) || $0 == 0 } ?? 0
        let tail = (0...count).last { after.hasPrefix(String(characters[(count - $0)...])) || $0 == 0 } ?? 0
        let selectedInside = !selected.isEmpty && composing.text.contains(selected)
        if head == count, selected.isEmpty, current == count {
            notedFieldDifference = nil
            return
        }
        func kind(_ length: Int) -> String { length == 0 ? "なし" : (length == count ? "全部" : "一部") }
        let difference = "前\(kind(head))・後\(kind(tail))・選択\(selected.isEmpty ? "なし" : (selectedInside ? "入力中の文字の一部" : "ほかの文字"))・カーソル\(current == count ? "末尾" : "途中")"
        guard difference != notedFieldDifference else { return }
        notedFieldDifference = difference
        KeyboardLog.add(
            "入力中の文字と入力欄: 入力中\(count)文字（カーソル\(current)文字目）、入力欄は前\(before.count)・後\(after.count)・選択\(selected.count)文字。"
                + "カーソルの前が入力中の先頭\(head)文字と、後が末尾\(tail)文字と一致（\(difference)）"
        )
    }

    #if DEBUG
    /// Debug builds only (the E2E tests read these lines): what iOS reports about the field at this moment, lengths only
    func probeField(_ when: String) {
        guard isComposing else { return }
        let before = proxy?.documentContextBeforeInput
        let after = proxy?.documentContextAfterInput
        let selected = proxy?.selectedText
        func length(_ text: String?) -> String { text.map { String($0.count) } ?? "nil" }
        let target = composing.text
        KeyboardLog.add(
            .conversion,
            "PROBE \(when): 前\(length(before))・後\(length(after))・選択\(length(selected))、hasText \(proxy?.hasText ?? false)、"
                + "入力中\(target.count)（カーソル\(composing.cursor)）、"
                + "前が入力中の全部で終わる \((before ?? "").hasSuffix(target))、前が入力中を含む \((before ?? "").contains(target))、"
                + "後が入力中を含む \((after ?? "").contains(target))、選択が入力中と同じ \(selected == target)"
        )
    }
    #endif

    private func observeField() -> ExternalTextChange.Observation {
        ExternalTextChange.Observation(
            beforeLength: (proxy?.documentContextBeforeInput ?? "").count,
            afterLength: (proxy?.documentContextAfterInput ?? "").count,
            selectedLength: (proxy?.selectedText ?? "").count,
            hasText: proxy?.hasText ?? false,
            composingLength: composing.text.count
        )
    }

    private func discardComposition(_ observation: ExternalTextChange.Observation, note: String) {
        KeyboardLog.add("入力欄の変化: \(observation.summary) → 入力欄が空にされたので、入力中の文字を破棄\(note)")
        finishComposition()
        resetCompletion()
    }

    /// Commit as hiragana without converting
    func commitAsIs() {
        guard isComposing else { return }
        commitMarkedText(as: composing.text)
        notifyCommit(of: composing.text, chosen: nil)
        finishComposition()
    }

    /// Replace the unconfirmed text with the given text and commit it.
    /// If committing with "setMarkedText → unmarkText", then when the remainder is shown as unconfirmed again right after (partial commit),
    /// the commit is deferred, the committed text disappears, and the remainder gets committed instead.
    /// insertText replaces the unconfirmed text and commits it, so use that
    private func commitMarkedText(as text: String) {
        proxy?.insertText(text)
    }

    private func finishComposition() {
        cancelCandidateRequests()
        composing = ComposingBuffer()
        candidates = []
        isComposing = false
        isCandidatePanelOpen = false
        selectedCandidate = nil
        composingText = ""
        targetText = ""
        // Nothing waits for this, so it does not block the keys (unit tests run it in place, to read the saved learning right after)
        let finish: () -> Void = {
            Self.sharedConverter?.endComposition()
        }
        if Self.convertsInBackground {
            Self.converterQueue.async(execute: finish)
        } else {
            Self.converterQueue.sync(execute: finish)
        }
    }

    // MARK: - Display

    /// Show the composing text again with an underline (unconfirmed) and fetch the candidates again
    /// Only the part from the start to the cursor is converted. Moving the cursor with the arrow keys changes to the candidates for that range
    private func refresh() {
        isComposing = true
        let target = composing.textBeforeCursor
        let text = composing.text
        // Show the range to convert as selected (when the range is the whole text, just put the cursor at the end)
        let targetLength = (target as NSString).length
        let isWhole = composing.isAtEnd
        proxy?.setMarkedText(
            text,
            selectedRange: isWhole
                ? NSRange(location: (text as NSString).length, length: 0)
                : NSRange(location: 0, length: targetLength)
        )
        composingText = text
        targetText = target
        // While the range is being shrunk, do not show prediction candidates.
        // Predictions include readings beyond the range ("感じ" for "かん"), so choosing one would overlap the remaining text ("感じじ")
        // The text before the composing text is given as context (it reads the sentence so far)
        var context = proxy?.documentContextBeforeInput ?? ""
        if context.hasSuffix(text) {
            context.removeLast(text.count)
        }
        requestCandidates(for: ConversionRequest(reading: target, leftContext: context, allowsPrediction: isWhole, usesZenzai: usesZenzai))
    }

    // MARK: - Candidate requests

    /// The newest request asked for, and the newest one whose result is on screen (main thread only)
    private var requestedGeneration = 0
    private var appliedGeneration = 0
    private let candidateRequests = CandidateRequests()
    /// The engine that gave `candidates` (nil if it gave none)
    private var candidatesEngine: KeyboardSettings.ConversionEngineKind?

    /// Ask the conversion engine for candidates. The keys stay responsive while it works: the result is shown when it
    /// arrives, and a request that a newer one has replaced is skipped (fast typing converts only the latest text)
    private func requestCandidates(for request: ConversionRequest) {
        requestedGeneration += 1
        let generation = requestedGeneration
        candidateRequests.request(generation)
        let halfWidth = offersHalfWidthKatakana
        let work = { [weak self] in
            guard let self, self.candidateRequests.isLatest(generation) else { return }
            let start = Date()
            let converter = self.converter
            let conversionStart = Date()
            var results = converter.candidates(for: request)
            let engine = results.isEmpty ? nil : Self.runningEngineKind
            Self.conversionObserver?.didConvert(time: Date().timeIntervalSince(conversionStart), engine: Self.runningEngineKind)
            results = Self.suppressedWords.removed(from: results)
            if halfWidth {
                results = HalfWidthKatakana.adding(to: results, reading: request.reading)
            }
            let elapsed = Date().timeIntervalSince(start)
            if elapsed > 0.3 {
                KeyboardLog.add("変換に時間がかかった（\(Int(elapsed * 1000))ms、\(request.reading.count)文字）")
            }
            self.candidateRequests.finish(generation, results, engine: engine)
        }
        guard Self.convertsInBackground else {
            Self.converterQueue.sync(execute: work)
            applyFinishedCandidates()
            return
        }
        Self.converterQueue.async {
            work()
            DispatchQueue.main.async { [weak self] in
                self?.applyFinishedCandidates()
            }
        }
    }

    /// Show the result of the latest request if it has arrived (main thread)
    private func applyFinishedCandidates() {
        guard let results = candidateRequests.take(requestedGeneration), isComposing else { return }
        appliedGeneration = requestedGeneration
        candidates = results.candidates
        candidatesEngine = results.engine
        // While the candidate list is open, keep the first candidate selected even after the range changes
        selectedCandidate = isCandidatePanelOpen && !candidates.isEmpty ? 0 : nil
        if selectedCandidate != nil {
            showSelectedCandidate()
        }
    }

    /// Wait for a candidate request that is still running and show its result.
    /// Used before an action that must match the text being typed now (convert, commit with the selected candidate)
    func waitForCandidates() {
        guard isComposing, appliedGeneration < requestedGeneration else { return }
        Self.converterQueue.sync {}
        applyFinishedCandidates()
    }

    /// Forget requests still running (their results are not shown)
    private func cancelCandidateRequests() {
        requestedGeneration += 1
        appliedGeneration = requestedGeneration
        candidateRequests.request(requestedGeneration)
    }

    private func showMarkedText(_ text: String) {
        proxy?.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0))
    }
}

/// The decision when the text field changes on the app's side while composing (independent of the screen, so it can be unit tested)
enum ExternalTextChange {
    /// What could be read from iOS about the text field (not the text itself, only lengths)
    struct Observation: Equatable {
        var beforeLength: Int
        var afterLength: Int
        var selectedLength: Int
        /// Whether the text field has text (iOS tells us; includes the composing text)
        var hasText: Bool
        var composingLength: Int

        /// For logging (the text is not written)
        var summary: String {
            "前\(beforeLength)・後\(afterLength)・選択\(selectedLength)文字、文字あり: \(hasText ? "はい" : "いいえ")、入力中\(composingLength)文字"
        }
    }

    enum Decision: Equatable {
        /// Keep the composing text (an ordinary change)
        case keep
        /// The text field was really emptied (for example, sent without committing in LINE). Discard the composing text
        case discard
        /// It looks empty but the text field has text. It is unclear, so look again a little later
        case recheck
    }

    static func decide(_ observation: Observation) -> Decision {
        guard observation.beforeLength == 0, observation.afterLength == 0 else { return .keep }
        // If there is selected text (such as a part added by completion), it is not empty
        guard observation.selectedLength == 0, !observation.hasText else { return .recheck }
        return .discard
    }
}

/// Where the field's cursor sits inside the composing text (independent of the screen, so it can be unit tested)
enum ComposingCursor {
    /// The number of characters of `text` before the field's cursor, when the cursor is strictly inside the composing
    /// text and not where ours (`current`) already is. nil when the field agrees with us, or when it is not clear:
    /// the text around the cursor does not line up with the composing text, or lines up in more than one place
    static func tappedPosition(in text: String, before: String, after: String, current: Int) -> Int? {
        let characters = Array(text)
        guard characters.count > 1 else { return nil }
        var inside: [Int] = []
        for position in 0...characters.count {
            let head = String(characters[..<position])
            let tail = String(characters[position...])
            guard head.isEmpty || before.hasSuffix(head), tail.isEmpty || after.hasPrefix(tail) else { continue }
            if position == current {
                return nil
            }
            if position > 0, position < characters.count {
                inside.append(position)
            }
        }
        return inside.count == 1 ? inside[0] : nil
    }
}

/// Hand-over between the main thread and the converter queue for candidate requests (lock-protected)
private final class CandidateRequests {
    private let lock = NSLock()
    private var latest = 0
    private var finished: (generation: Int, candidates: [ConversionCandidate], engine: KeyboardSettings.ConversionEngineKind?)?

    /// Record the newest request (requests older than this are skipped or discarded)
    func request(_ generation: Int) {
        lock.lock()
        defer { lock.unlock() }
        latest = generation
        if let finished, finished.generation != generation {
            self.finished = nil
        }
    }

    func isLatest(_ generation: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return latest == generation
    }

    func finish(_ generation: Int, _ candidates: [ConversionCandidate], engine: KeyboardSettings.ConversionEngineKind?) {
        lock.lock()
        defer { lock.unlock() }
        guard latest == generation else { return }
        finished = (generation, candidates, engine)
    }

    /// The result for the given request, once (nil if it has not arrived or was replaced)
    func take(_ generation: Int) -> (candidates: [ConversionCandidate], engine: KeyboardSettings.ConversionEngineKind?)? {
        lock.lock()
        defer { lock.unlock() }
        guard let finished, finished.generation == generation else { return nil }
        self.finished = nil
        return (finished.candidates, finished.engine)
    }
}
