import SwiftUI
import UIKit

/// The keyboard extension's entry point. Hosts the SwiftUI keyboard screen (Kanaria Dev's is a subclass)
class KeyboardViewController: UIInputViewController {
    /// Created right before the keyboard is first shown, not with the controller.
    /// iOS creates and loads keyboard controllers it never shows, and keeps some of them alive for the life of the process
    /// (they are never released, so nothing here can free them). Those must not each hold a KeyboardState
    private var state: KeyboardState?
    /// The keyboard screen. It may remain on the iOS side after closing, so on termination empty its contents and release the state
    private var host: UIHostingController<AnyView>?
    /// Measure the time from loading to display
    private var loadedAt = Date()
    /// The keyboard's height. It grows while the syntax row (Markdown and others) is shown
    private var heightConstraint: NSLayoutConstraint?
    /// How many times the current height was set again because iOS had not applied it (limited, so it cannot loop)
    private var heightRetries = 0
    /// Between viewDidAppear and viewWillDisappear (the height is checked only then, not while the keyboard animates in)
    private var hasAppeared = false
    private var oneTimeCodeSwitch = OneTimeCodeSwitch()
    /// What the field was for when last logged
    private var loggedContentType: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        loadedAt = Date()
        KeyboardLog.sessionStarted()
        KeyboardLog.add("読み込み（フルアクセス: \(hasFullAccess ? "オン" : "オフ")）")
        Self.register(self)
        Self.lastLoadedAt = Date()
        KeyboardLog.add("キーボード画面の生きている数: \(Self.liveControllerCount)（表示中 \(Self.visibleCount)、この画面: \(Self.shortID(self))）")

        // Put the contents in right before display (iOS may create and keep keyboards that are never shown, so keep that lightweight)
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        self.host = host
        host.view.backgroundColor = .clear
        // Keep the contents from being pushed down by the margin (safe area) iOS takes at the top of the keyboard
        host.safeAreaRegions = []
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(host)
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)

        // Notices when iOS puts this keyboard's view back into a window without calling viewWillAppear
        // (seen in split view on a foldable's inner display: the keyboard came back empty)
        let watcher = WindowWatcherView()
        watcher.isUserInteractionEnabled = false
        watcher.onWindowChange = { [weak self] in self?.restoreContentIfShownWithoutAppearing(trigger: "画面への追加") }
        view.addSubview(watcher)
        #if DEBUG
        // Whether iOS tells the keyboard about leaving the app before it deletes the unconfirmed text
        for name in [Notification.Name.NSExtensionHostWillResignActive, .NSExtensionHostDidEnterBackground] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in
                KeyboardLog.add(.conversion, "HOST \(name.rawValue)")
            }
        }
        #endif

        // Decide the height ourselves (so it is not stretched to iOS's default height)
        (view as? UIInputView)?.allowsSelfSizing = true
        let height = view.heightAnchor.constraint(equalToConstant: KeyboardView.totalHeight)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        heightConstraint = height
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        #if DEBUG
        // Which controller is shown (a crash while reading the proxy below leaves no other line)
        KeyboardLog.add("表示を開始する画面: \(Self.shortID(self))（生きている画面: \(Self.liveControllers.map { Self.shortID($0) }.joined(separator: ", "))）")
        #endif
        let proxy = textDocumentProxy
        let contentType = proxy.textContentType.map { $0?.rawValue ?? "なし" } ?? "なし"
        notedKeyboardType = proxy.keyboardType ?? .default
        KeyboardLog.add("表示の準備（入力欄の種類: \(Self.keyboardTypeName(proxy.keyboardType ?? .default))、内容: \(contentType)）")
        let state = makeStateIfNeeded()
        state.confirmTextLeftInField()
        if !isShowingKeyboard {
            isShowingKeyboard = true
            host?.rootView = AnyView(KeyboardView(state: state))
        }
        KeyboardLog.keyboardShown()
        KeyboardLog.add("iOS の地球儀: \(state.needsGlobeKey ? "なし（地球儀キーで次のキーボードへ）" : "あり")")
        state.reloadSettings()
        requestSystemLexicon()
        state.prepare(for: proxy.keyboardType ?? .default)
        state.prepareSyntax(for: proxy.textContentType??.rawValue)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let elapsed = Int(Date().timeIntervalSince(loadedAt) * 1000)
        KeyboardLog.add("表示（読み込みから \(elapsed)ms、幅 \(Int(view.bounds.width))pt、高さ \(Int(view.bounds.height))pt）")
        stopDelayingTouches()
        hasAppeared = true
        heightRetries = 0
        reapplyHeightIfIgnored()
        leaveOneTimeCodeFieldIfNeeded()
    }

    /// In a field for a one-time code, move to the next keyboard if that setting is on (OneTimeCodeSwitch).
    /// iOS has no way to name the keyboard to move to: it picks the next one of those the user added.
    /// Only after the keyboard has appeared, since iOS is still putting it on screen before that
    private func leaveOneTimeCodeFieldIfNeeded() {
        guard hasAppeared else { return }
        let contentType = textDocumentProxy.textContentType??.rawValue
        if contentType != loggedContentType {
            loggedContentType = contentType
            KeyboardLog.add("入力欄の内容の種類: \(contentType ?? "なし")")
        }
        guard oneTimeCodeSwitch.shouldSwitch(contentType: contentType, isOn: KeyboardSettings.leavesOneTimeCodeFields) else { return }
        KeyboardLog.add("認証コードの欄なので、次のキーボードに切り替える")
        advanceToNextInputMode()
    }

    // MARK: - The iOS user dictionary

    /// Ask iOS for the supplementary lexicon (the "user dictionary" = text replacements in Settings, plus names from Contacts and so on)
    /// and give it to the state, which puts the words that can be candidates into the conversion engine.
    /// On a device the answer comes in a few ms (on the simulator it never came)
    private func requestSystemLexicon() {
        let start = Date()
        requestSupplementaryLexicon { [weak self] lexicon in
            let pairs = lexicon.entries.map { (input: $0.userInput, word: $0.documentText) }
            KeyboardLog.add("iOS のレキシコン: \(pairs.count)件（\(Int(Date().timeIntervalSince(start) * 1000))ms）")
            self?.state?.setSystemLexicon(pairs)
        }
    }

    private func makeStateIfNeeded() -> KeyboardState {
        if let state {
            return state
        }
        DefaultEngine.decideInKeyboard(learningDirectory: KeyboardState.learningDirectory, hasFullAccess: hasFullAccess)
        let state = KeyboardState()
        state.controller = self
        state.needsGlobeKey = needsInputModeSwitchKey
        state.onHeightChange = { [weak self] height in
            guard let self, let constraint = self.heightConstraint, constraint.constant != height else { return }
            constraint.constant = height
            self.heightRetries = 0
        }
        updateRoom(of: state)
        // A new state may start taller than the default (QWERTY with the number row, used last time)
        state.onHeightChange?(state.keyboardHeight)
        self.state = state
        return state
    }

    /// To distinguish gestures at the screen edge (such as the swipe-back), iOS withholds touches near the edge for a while.
    /// If the finger lifts during that time, the "press" arrives late and the left-edge candidate and keys respond poorly, so keep it from delaying them
    private func stopDelayingTouches() {
        guard let recognizers = view.window?.gestureRecognizers else { return }
        var changed = 0
        for recognizer in recognizers where recognizer.delaysTouchesBegan {
            recognizer.delaysTouchesBegan = false
            changed += 1
        }
        if changed > 0 {
            KeyboardLog.add("端のタッチを遅らせる設定を \(changed) 個オフにした")
        }
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        // A warning arrives simultaneously for as many keyboards as remain, so log only once every 5 seconds overall
        if Date().timeIntervalSince(Self.lastMemoryWarningLog) > 5 {
            Self.lastMemoryWarningLog = Date()
            KeyboardLog.add("⚠️ iOS からメモリ不足の警告")
        }
        state?.releaseMemory(reason: "メモリ不足の警告", includingConverter: true)
    }

    private static var lastMemoryWarningLog = Date.distantPast

    private final class WeakController {
        weak var value: KeyboardViewController?
        init(_ value: KeyboardViewController) { self.value = value }
    }

    /// Every loaded keyboard controller that is still alive (weak, so a released one drops out by itself)
    private static var controllers: [WeakController] = []
    /// When a keyboard controller was last loaded (one that is about to be shown has not appeared yet)
    private static var lastLoadedAt = Date.distantPast

    private static func register(_ controller: KeyboardViewController) {
        controllers.removeAll { $0.value == nil || $0.value === controller }
        controllers.append(WeakController(controller))
    }

    private static var liveControllers: [KeyboardViewController] {
        controllers.removeAll { $0.value == nil }
        return controllers.compactMap(\.value)
    }

    /// A short identifier of a controller for the log
    private static func shortID(_ controller: KeyboardViewController) -> String {
        String(UInt(bitPattern: ObjectIdentifier(controller).hashValue) & 0xFFFFF, radix: 16)
    }

    /// The number of loaded keyboard controllers still alive (shown or not)
    static var liveControllerCount: Int { liveControllers.count }

    /// The number of keyboards currently displayed. Worked out from the live controllers each time instead of a counter,
    /// so a controller released without viewDidDisappear (or any missed callback) cannot leave it off by one
    static var visibleCount: Int {
        liveControllers.filter { $0.isShowingKeyboard }.count
    }
    /// If memory exceeds this at close, terminate the keyboard so it relaunches clean next time (the limit is about 150MB)
    private static let restartThresholdMB: Double = 90
    private var isShowingKeyboard = false

    /// When the text field's contents change on the app's side (for example, the field is emptied after sending)
    override func textDidChange(_ textInput: (any UITextInput)?) {
        super.textDidChange(textInput)
        noteKeyboardType(textDocumentProxy.keyboardType ?? .default)
        state?.handleExternalTextChange()
        // Also called when focus moves to another field while the keyboard stays up
        state?.prepare(for: textDocumentProxy.keyboardType ?? .default)
        state?.prepareSyntax(for: textDocumentProxy.textContentType??.rawValue)
        leaveOneTimeCodeFieldIfNeeded()
    }

    #if DEBUG
    override func selectionDidChange(_ textInput: (any UITextInput)?) {
        super.selectionDidChange(textInput)
        state?.probeField("selectionDidChange")
    }

    override func textWillChange(_ textInput: (any UITextInput)?) {
        super.textWillChange(textInput)
        state?.probeField("textWillChange")
    }
    #endif

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        // On devices without a home button iOS shows the globe key below, so we do not show our own.
        // Read it on every layout even before the state exists (a controller that is not shown yet), as before the state was created lazily.
        // When this read was skipped, the first read of the text document proxy happened in viewWillAppear, and there UIKit crashed now and then
        // inside -[_UITextDocumentInterface _controllerState] (unrecognized selector: it messages a freed object) in the extension E2E tests
        let needsGlobeKey = needsInputModeSwitchKey
        if let state, state.needsGlobeKey != needsGlobeKey {
            state.needsGlobeKey = needsGlobeKey
        }
    }

    private func updateRoom(of state: KeyboardState) {
        state.setRoom(width: view.bounds.width, isShort: traitCollection.verticalSizeClass == .compact)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if let state {
            // After this layout pass, since it can change the height
            DispatchQueue.main.async { [weak self, weak state] in
                guard let state else { return }
                self?.updateRoom(of: state)
            }
        }
        reapplyHeightIfIgnored()
        restoreContentIfShownWithoutAppearing(trigger: "レイアウト")
    }

    /// The contents are emptied in viewDidDisappear. In split view iOS sometimes sends viewWillDisappear/viewDidDisappear
    /// while the keyboard stays on screen (or shows it again without viewWillAppear), and the keyboard is then shown empty.
    /// When the view is in a visible window but the contents are empty, put the keyboard back
    private func restoreContentIfShownWithoutAppearing(trigger: String) {
        guard !isShowingKeyboard, let state, let window = view.window, !window.isHidden,
              view.bounds.height > 0, view.bounds.width > 0 else { return }
        isShowingKeyboard = true
        host?.rootView = AnyView(KeyboardView(state: state))
        KeyboardLog.add("⚠️ 表示の通知なしで画面に出ていたので中身を戻した（\(trigger)、高さ \(Int(view.bounds.height))pt、この画面: \(Self.shortID(self))）")
        KeyboardLog.keyboardShown()
        state.reloadSettings()
        let proxy = textDocumentProxy
        state.prepare(for: proxy.keyboardType ?? .default)
        state.prepareSyntax(for: proxy.textContentType??.rawValue)
    }

    /// When the keyboard comes back after the app showed a sheet with its own text field (a field without syntax keys),
    /// iOS sometimes keeps the old height and does not apply the new constant (with the syntax row added).
    /// The SwiftUI contents then have the new height in a shorter view, and their top and bottom are cut off.
    /// When the view's height does not match the constraint, set the constraint again (a few times per height at most)
    private func reapplyHeightIfIgnored() {
        guard hasAppeared, view.window != nil, let constraint = heightConstraint else { return }
        let wanted = constraint.constant
        let actual = view.bounds.height
        guard actual > 0, abs(actual - wanted) > 1, heightRetries < 3 else { return }
        heightRetries += 1
        KeyboardLog.add("高さが反映されていない（\(Int(actual))pt、指定は \(Int(wanted))pt）ので指定し直す")
        // After this layout pass: changing constraints inside it is not picked up by the keyboard's container
        DispatchQueue.main.async { [weak self] in
            guard let self, let constraint = self.heightConstraint, constraint.constant == wanted else { return }
            constraint.isActive = false
            constraint.isActive = true
            self.view.invalidateIntrinsicContentSize()
            self.view.setNeedsLayout()
            self.view.superview?.setNeedsLayout()
        }
    }

    /// What is on screen now (used only by Kanaria Dev). nil before the keyboard was ever shown, and while iOS moves it in or out
    var snapshot: KeyboardSnapshot? {
        guard let state, let window = view.window, hasAppeared || !isShowingKeyboard else { return nil }
        func countKeys(_ view: UIView) -> Int {
            view.subviews.reduce(view is KeyTouchView ? 1 : 0) { $0 + countKeys($1) }
        }
        return KeyboardSnapshot(
            isOnScreen: !window.isHidden, width: view.bounds.width, height: view.bounds.height,
            wantedHeight: Double(heightConstraint?.constant ?? view.bounds.height), keyCount: countKeys(view),
            isCovered: state.isCandidatePanelOpen || state.isEmojiVisible, composition: state.compositionInField
        )
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        hasAppeared = false
        oneTimeCodeSwitch.keyboardClosed()
        KeyboardLog.add("閉じる")
        // If the keyboard closes while composing, commit as hiragana
        state?.keyboardWillClose()
        state?.cancelClipboardConfirmation()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // In split view iOS has been seen to report closing while the keyboard stays on screen; record whether the view is still in a window
        let stillInWindow = view.window.map { $0.isHidden ? "（画面には付いたまま、非表示）" : "（画面には付いたまま）" } ?? ""
        KeyboardLog.add("閉じた（生きている数: \(KeyboardState.liveCount)）\(stillInWindow)")
        KeyTouchStats.flush()
        state?.releaseMemory(reason: "閉じた", includingConverter: false)
        // iOS may keep this screen after closing, so detach the SwiftUI contents
        if isShowingKeyboard {
            isShowingKeyboard = false
            clearContent()
        }
        KeyboardLog.sessionEnded(visibleCount: Self.visibleCount)
        Self.restartIfMemoryIsHigh()
    }

    /// If memory has grown too much, make sure no keyboard is displayed and then terminate the process.
    /// iOS relaunches it clean the next time a keyboard opens, which is safer than being force-killed while typing
    private static func restartIfMemoryIsHigh() {
        guard let mb = KeyboardLog.memoryMB(), mb > restartThresholdMB else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard let mb = KeyboardLog.memoryMB(), mb > restartThresholdMB else { return }
            guard visibleCount == 0 else {
                KeyboardLog.add("メモリが \(Int(mb))MB だが、表示中のキーボードがある（\(visibleCount)）ので終了を見送る")
                return
            }
            // A keyboard loaded just now has not called viewWillAppear yet, but is about to be shown
            guard Date().timeIntervalSince(lastLoadedAt) > 2 else {
                KeyboardLog.add("メモリが \(Int(mb))MB だが、読み込んだばかりのキーボードがあるので終了を見送る")
                return
            }
            KeyboardLog.add("メモリが \(Int(mb))MB まで増えたので、キーボードを終了して起動し直す")
            KeyboardLog.sessionEnded(visibleCount: 0)
            KeyboardLog.flush()
            exit(0)
        }
    }

    /// Empty the SwiftUI contents and have it take effect immediately.
    /// Merely changing rootView can be slow to take effect for views not on screen, leaving the old view tree (which holds the state) behind
    private func clearContent() {
        guard let host else { return }
        host.rootView = AnyView(EmptyView())
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
    }

    /// The kind of field last written to the log
    private var notedKeyboardType: UIKeyboardType?

    /// The keyboard can stay up while the user moves to another kind of field. Write that down, so the lines after it
    /// (such as composing text discarded because the field was emptied) can be told apart by field
    private func noteKeyboardType(_ type: UIKeyboardType) {
        guard type != notedKeyboardType else { return }
        notedKeyboardType = type
        KeyboardLog.add("入力欄の種類が変わった: \(Self.keyboardTypeName(type))")
    }

    /// The kind of keyboard the text field asks for (iOS may switch to the standard keyboard for fields such as phone numbers)
    private static func keyboardTypeName(_ type: UIKeyboardType) -> String {
        switch type {
        case .default: "標準"
        case .asciiCapable: "英数字"
        case .numbersAndPunctuation: "数字と記号"
        case .URL: "URL"
        case .numberPad: "数字"
        case .phonePad: "電話番号"
        case .namePhonePad: "名前と電話番号"
        case .emailAddress: "メールアドレス"
        case .decimalPad: "小数"
        case .twitter: "Twitter"
        case .webSearch: "Web 検索"
        case .asciiCapableNumberPad: "英数字の数字"
        @unknown default: "その他(\(type.rawValue))"
        }
    }

    deinit {
        KeyboardLog.add("終了")
        // If the screen (SwiftUI) stays alive holding the state, the conversion engine stays in memory with it.
        // Empty the screen's contents and release the large things the state holds first
        MainActor.assumeIsolated {
            // The displayed count needs no update: this controller is already gone from the weak registry
            isShowingKeyboard = false
            clearContent()
            // Detach the SwiftUI container itself from the screen. Even if iOS keeps this keyboard screen, do not leave the contents (the view tree holding the state)
            if let host {
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
            }
            host = nil
            state?.tearDown()
            Self.restartIfMemoryIsHigh()
        }
        KeyboardLog.sessionEnded(visibleCount: Self.visibleCount)
    }
}

/// An invisible view that reports when it is put into (or taken out of) a window
private final class WindowWatcherView: UIView {
    var onWindowChange: (() -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        // After this pass, once the keyboard's view has its size in the new window
        DispatchQueue.main.async { [weak self] in self?.onWindowChange?() }
    }
}
