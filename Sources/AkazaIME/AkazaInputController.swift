import Cocoa
import InputMethodKit

extension Notification.Name {
    static let romkanTableDidChange = Notification.Name("AkazaIMERomkanTableDidChange")
}

struct ComposingSnapshot {
    let composedHiragana: String
    let romajiBuffer: String
    let rawRomajiInput: String
}

@objc(AkazaInputController)
class AkazaInputController: IMKInputController {
    var composedHiragana: String = ""
    var rawRomajiInput: String = ""
    let romajiConverter = RomajiConverter(tableName: Settings.shared.romkanTable)
    var inputState: InputState = .composing
    static let candidateWindow = CandidateWindowController()
    var inputHistory: [ComposingSnapshot] = []
    var functionKeyState: FunctionKeyState?
    var alternativeSelectionState: AlternativeSelectionState?
    var leftContext = LeftContext()

    override init!(server: IMKServer!, delegate: Any!, client inputClient: Any!) {
        super.init(server: server, delegate: delegate, client: inputClient)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRomkanTableDidChange),
            name: .romkanTableDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleServerDidBecomeReady),
            name: .akazaServerDidBecomeReady,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self, name: .romkanTableDidChange, object: nil)
        NotificationCenter.default.removeObserver(self, name: .akazaServerDidBecomeReady, object: nil)
    }

    @objc private func handleRomkanTableDidChange() {
        resetToComposing()
        romajiConverter.reload(tableName: Settings.shared.romkanTable)
    }

    var pendingSuggestRequestID: Int?
    var latestSuggestYomi: String?
    /// 変換の準備ができたら行う処理。準備中に最後に求められた変換かサジェストだけを覚える。
    var actionWhenServerReady: (() -> Void)?

    var candidateWindowVisibilityPolicy: CandidateWindowVisibilityPolicy {
        CandidateWindowVisibilityPolicy(
            showPredictiveCandidates: Settings.shared.showPredictiveCandidates
        )
    }

    // 大文字 ASCII を入力したときに true になる直接入力モード。
    // このモードでは後続の printable ASCII もローマ字変換せず preedit に積み、
    // スペースで変換せずそのままコミットする（例: "Java" → "Java"）。
    var isDirectInputMode = false

    var hasPreedit: Bool {
        if functionKeyState != nil { return true }
        if alternativeSelectionState != nil { return true }
        switch inputState {
        case .composing:
            return !composedHiragana.isEmpty || !romajiConverter.pendingRomaji.isEmpty
        case .suggesting:
            return true
        case .converting:
            return true
        }
    }

    // MARK: - Main event handler

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event = event, event.type == .keyDown else { return false }
        guard let client = sender as? (any IMKTextInput) else { return false }

        let handled = handleKeyDown(event, client: client)
        if !handled {
            // 改行やカーソル移動、文字の削除など、アプリケーションが処理するキーのあとは、
            // 直前に確定した語の続きとは限らない
            leftContext.clear()
        }
        return handled
    }

    private func handleKeyDown(_ event: NSEvent, client: any IMKTextInput) -> Bool {
        let keyCode = event.keyCode

        if isJISKanaKey(keyCode) { return true }

        if isBackspaceEvent(event, keyCode: keyCode) {
            return handleBackspaceEvent(event: event, client: client)
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if let functionKeyCode = resolveFunctionKeyCode(keyCode: keyCode, flags: flags), hasPreedit {
            return handleFunctionKeyFromAnyState(keyCode: functionKeyCode, client: client)
        }
        if Self.isFunctionKey(keyCode) { return false }
        return handleNonFunctionKey(flags: flags, event: event, keyCode: keyCode, client: client)
    }

    // MARK: - Composing state

    private func handleComposingState(event: NSEvent, keyCode: UInt16, client: any IMKTextInput) -> Bool {
        if functionKeyState != nil {
            if keyCode == 53 { return handleEscapeInFunctionKey(client: client) } // Escape
            commitFunctionKeyState(client: client)
            if keyCode == 36 { return true } // Enter
        }

        switch keyCode {
        case 49: // Space
            return handleSpaceInComposing(client: client)
        case 36: // Enter
            return handleEnterInComposing(client: client)
        case 53: // Escape
            return handleEscapeInComposing(client: client)
        case 51: // Backspace
            return handleBackspaceInComposing(client: client)
        case 48: // Tab - let system handle focus navigation
            return false
        case 123, 124, 125, 126: // Arrow keys (Left, Right, Down, Up)
            // If we have preedit, consume the arrow key without doing anything
            // If no preedit, let the system handle it (return false)
            return hasPreedit
        default:
            return handleCharacterInput(event: event, client: client)
        }
    }

    private func handleSpaceInComposing(client: any IMKTextInput) -> Bool {
        guard hasPreedit else { return false }

        var text = composedHiragana
        if let flushed = romajiConverter.flush() {
            text += flushed
        }
        guard !text.isEmpty else { return false }

        // 直接入力モードではかな変換せずそのままコミット（例: "Java" → "Java"）
        if isDirectInputMode {
            commitText(text, client: client)
            rememberCommitted(text)
            composedHiragana = ""
            isDirectInputMode = false
            clearInputHistory()
            Self.candidateWindow.hide()
            return true
        }

        // 変換結果が返るまでひらがなのままマークアップして表示
        composedHiragana = text
        clearInputHistory()
        updateComposingMarkedText(client: client)
        Self.candidateWindow.hide()

        cancelPendingSuggest()
        startConversionWhenReady(yomi: text, client: client)
        return true
    }

    func startConversion(yomi text: String, client: any IMKTextInput) {
        akazaClient.convertAsync(yomi: text, context: leftContext) { [weak self] result in
            guard let self = self else { return }
            // 変換待ち中に別のキーが押されて状態が変わった場合は無視
            guard case .composing = self.inputState else { return }
            guard self.composedHiragana == text else { return }
            guard let result = result, !result.isEmpty else { return }

            let session = ConversionSession(originalHiragana: text, clauses: result)
            self.inputState = .converting(session)
            self.composedHiragana = ""
            self.updateConvertingMarkedText(client: client)
            self.updateConversionCandidateWindow(client: client, trigger: .conversionStarted)
        }
    }

    private func handleEnterInComposing(client: any IMKTextInput) -> Bool {
        guard hasPreedit else { return false }

        var text = composedHiragana
        if let flushed = romajiConverter.flush() {
            text += flushed
        }
        guard !text.isEmpty else {
            composedHiragana = ""
            isDirectInputMode = false
            clearInputHistory()
            Self.candidateWindow.hide()
            return true
        }

        commitText(text, client: client)
        rememberCommitted(text)
        composedHiragana = ""
        isDirectInputMode = false
        rawRomajiInput = ""
        clearInputHistory()
        Self.candidateWindow.hide()
        return true
    }

    private func handleEscapeInComposing(client: any IMKTextInput) -> Bool {
        guard hasPreedit else { return false }
        composedHiragana = ""
        isDirectInputMode = false
        rawRomajiInput = ""
        romajiConverter.clear()
        clearInputHistory()
        Self.candidateWindow.hide()
        updateComposingMarkedText(client: client)
        return true
    }

    func handleBackspaceInComposing(client: any IMKTextInput) -> Bool {
        guard !inputHistory.isEmpty else {
            return handleBackspaceWithoutHistoryInComposing(client: client)
        }

        // Skip snapshots with non-empty romajiBuffer to treat multi-key romaji sequences
        // (e.g. "ge" → "げ") as a single character for backspace purposes.
        var snapshot: ComposingSnapshot
        repeat {
            snapshot = inputHistory.removeLast()
        } while !snapshot.romajiBuffer.isEmpty && !inputHistory.isEmpty

        composedHiragana = snapshot.composedHiragana
        romajiConverter.setBuffer(snapshot.romajiBuffer)
        rawRomajiInput = snapshot.rawRomajiInput
        updateComposingMarkedText(client: client)
        scheduleSuggest(client: client)
        return true
    }

    func handleCharacterInput(event: NSEvent, client: any IMKTextInput) -> Bool {
        guard let characters = event.characters, !characters.isEmpty else { return false }
        for char in characters {
            guard let scalar = char.unicodeScalars.first?.value else { continue }
            if scalar == 0x08 { return handleBackspaceInComposing(client: client) }
            if scalar < 0x20 || scalar == 0x7F || (0xF700...0xF8FF).contains(scalar) { return true }
            saveInputSnapshot()
            rawRomajiInput.append(char)
            processCharacter(char, scalar: scalar)
        }
        updateComposingMarkedText(client: client)
        scheduleSuggest(client: client)
        return true
    }

    // MARK: - Input history

    private func saveInputSnapshot() {
        let snapshot = ComposingSnapshot(
            composedHiragana: composedHiragana,
            romajiBuffer: romajiConverter.pendingRomaji,
            rawRomajiInput: rawRomajiInput
        )
        inputHistory.append(snapshot)
    }

    func clearInputHistory() {
        inputHistory.removeAll()
    }
}

// MARK: - Key event routing

extension AkazaInputController {
    /// ファンクションキーコードを解決する。
    /// JISキーボード: Ctrl+: (keyCode 39) → F10
    /// USキーボード: Ctrl+Shift+; (keyCode 41) → `:` → F10
    private func resolveFunctionKeyCode(
        keyCode: UInt16,
        flags: NSEvent.ModifierFlags
    ) -> UInt16? {
        if Self.isFunctionKey(keyCode) { return keyCode }
        return resolveCtrlShortcut(keyCode: keyCode, flags: flags)
    }

    private func resolveCtrlShortcut(
        keyCode: UInt16,
        flags: NSEvent.ModifierFlags
    ) -> UInt16? {
        if flags == .control {
            return switch keyCode {
            case 38: 97   // Ctrl+J → F6 (ひらがな)
            case 40: 98   // Ctrl+K → F7 (カタカナ)
            case 37: 101  // Ctrl+L → F9 (全角英数)
            case 41: 100  // Ctrl+; → F8 (半角カタカナ)
            case 39: 109  // Ctrl+: → F10 (半角英数) ※JISキーボード
            default: nil
            }
        }
        if flags == [.control, .shift] {
            return switch keyCode {
            case 41: 109  // Ctrl+Shift+; → Ctrl+: → F10 ※USキーボード
            default: nil
            }
        }
        return nil
    }

    private func isJISKanaKey(_ keyCode: UInt16) -> Bool {
        keyCode == 0x68 // kVK_JIS_Kana
    }

    private func handleNonFunctionKey(
        flags: NSEvent.ModifierFlags,
        event: NSEvent,
        keyCode: UInt16,
        client: any IMKTextInput
    ) -> Bool {
        if flags.contains(.command) || flags.contains(.control) || flags.contains(.option) {
            if hasPreedit { commitCurrentState(client: client) }
            return false
        }
        if let result = handleAlternativeSelection(event: event, keyCode: keyCode, client: client) {
            return result
        }
        switch inputState {
        case .composing:
            return handleComposingState(event: event, keyCode: keyCode, client: client)
        case .suggesting:
            return handleSuggestingState(event: event, keyCode: keyCode, client: client)
        case .converting:
            return handleConvertingState(event: event, keyCode: keyCode, client: client)
        }
    }
}

// MARK: - Commit helpers

extension AkazaInputController {
    func commitCurrentState(client: any IMKTextInput) {
        if alternativeSelectionState != nil {
            commitSelectedAlternative(client: client)
            return
        }
        switch inputState {
        case .composing:
            commitComposingText(client: client)
        case .suggesting:
            commitSuggestingText(client: client)
        case .converting:
            commitConvertingText(client: client)
        }
    }

    func commitComposingText(client: any IMKTextInput) {
        if functionKeyState != nil {
            commitFunctionKeyState(client: client)
            return
        }
        var text = composedHiragana
        if let flushed = romajiConverter.flush() {
            text += flushed
        }
        guard !text.isEmpty else {
            composedHiragana = ""
            isDirectInputMode = false
            clearInputHistory()
            return
        }
        commitText(text, client: client)
        rememberCommitted(text)
        composedHiragana = ""
        isDirectInputMode = false
        rawRomajiInput = ""
        clearInputHistory()
        Self.candidateWindow.hide()
    }

    func commitConvertingText(client: any IMKTextInput) {
        guard case .converting(let session) = inputState else { return }
        let text = session.committedText
        commitText(text, client: client)
        akazaClient.learnAsync(candidates: session.selectedCandidates, context: leftContext)
        leftContext.push(session.selectedCandidates)
        resetToComposing()
    }

    /// 変換せずに確定した文字列を、全体で 1 語とみなして覚える。
    func rememberCommitted(_ text: String, yomi: String? = nil) {
        leftContext.push([(surface: text, yomi: yomi ?? text)])
    }

    func resetToComposing() {
        cancelPendingSuggest()
        actionWhenServerReady = nil
        functionKeyState = nil
        alternativeSelectionState = nil
        inputState = .composing
        composedHiragana = ""
        isDirectInputMode = false
        rawRomajiInput = ""
        romajiConverter.clear()
        clearInputHistory()
        Self.candidateWindow.hide()
    }
}

// MARK: - Punctuation style

extension AkazaInputController {
    func applyPunctuationStyle(_ text: String) -> String {
        guard Settings.shared.punctuationStyle == .commaPeriod else { return text }
        return text.replacingOccurrences(of: "。", with: "．").replacingOccurrences(of: "、", with: "，")
    }
}

// MARK: - Activate / Deactivate

extension AkazaInputController {
    override open func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        // Secure Input 中は keyDown が IME に届かないが、activateServer は届くので、ここで検出する。
        SecureInputDiagnostics.logIfActive("activateServer")
        SecureInputNotifier.check()
    }

    override func deactivateServer(_ sender: Any!) {
        cancelPendingSuggest()
        endComposition(client: sender as? (any IMKTextInput))
        super.deactivateServer(sender)
    }

    /// 入力ソースの切り替えや、未確定文字列の外側のクリックなどで、アプリケーションが入力の終了を求めたときに呼ばれる。
    /// ここで確定しないと、未確定文字列をアプリケーションが確定したあとに
    /// deactivateServer でも確定してしまい、同じ文字列が二重に入ることがある (#67)。
    override func commitComposition(_ sender: Any!) {
        endComposition(client: (sender as? (any IMKTextInput)) ?? client())
    }

    private func endComposition(client: (any IMKTextInput)?) {
        // 未確定文字列がないときは client に何も送らない。
        // 空の setMarkedText でも、選択中の文字列を消してしまうおそれがある。
        if let client, hasPreedit {
            commitCurrentState(client: client)
            // 確定した文字列が client に未確定のまま残ると、あとで client が重ねて確定してしまう。
            showMarkedText(NSAttributedString(string: ""), client: client)
        }
        resetToComposing()
        leftContext.clear()
    }
}
