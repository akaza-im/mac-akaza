import Cocoa
import InputMethodKit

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
            return
        }
        commitText(text, client: client)
        rememberCommitted(text)
        composedHiragana = ""
        isDirectInputMode = false
        rawRomajiInput = ""
        Self.candidateWindow.hide()
    }

    func commitConvertingText(client: any IMKTextInput) {
        guard case .converting(let session) = inputState else { return }
        let text = session.committedText
        commitText(text, client: client)
        let words = session.learnableCandidates
        if !words.isEmpty {
            akazaClient.learnAsync(candidates: words, context: leftContext)
        }
        if session.hasEmoji {
            leftContext.clear()
        } else {
            leftContext.push(words)
        }
        resetToComposing()
    }

    /// 変換せずに確定した文字列を、全体で 1 語とみなして覚える。
    func rememberCommitted(_ text: String, yomi: String? = nil) {
        leftContext.push([(surface: text, yomi: yomi ?? text)])
    }

    func resetToComposing() {
        cancelPendingSuggest()
        actionWhenServerReady = nil
        uncorrectedYomi = nil
        latestSuggestYomi = nil
        functionKeyState = nil
        alternativeSelectionState = nil
        inputState = .composing
        composedHiragana = ""
        isDirectInputMode = false
        rawRomajiInput = ""
        romajiConverter.clear()
        Self.candidateWindow.hide()
    }
}
