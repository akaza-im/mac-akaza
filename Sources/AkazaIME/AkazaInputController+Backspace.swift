import Cocoa
import InputMethodKit

// MARK: - Backspace event handling
extension AkazaInputController {
    func isBackspaceEvent(_ event: NSEvent, keyCode: UInt16) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard !flags.contains(.command), !flags.contains(.option) else { return false }
        if keyCode == 51 { return true }
        guard let scalar = event.characters?.unicodeScalars.first?.value else { return false }
        return scalar == 0x08 || scalar == 0x7F
    }

    func handleBackspaceEvent(event: NSEvent, client: any IMKTextInput) -> Bool {
        if functionKeyState != nil {
            return handleEscapeInFunctionKey(client: client)
        }
        switch inputState {
        case .composing:
            return handleBackspaceInComposing(client: client)
        case .suggesting:
            return handleSuggestingState(event: event, keyCode: 51, client: client)
        case .converting:
            return handleConvertingState(event: event, keyCode: 51, client: client)
        }
    }

    func handleBackspaceInComposing(client: any IMKTextInput) -> Bool {
        guard !composedHiragana.isEmpty || !romajiConverter.pendingRomaji.isEmpty else { return false }
        // 読みだけを消すと、続けて打った文字の読みや、F10 で変換した結果に、消した文字が残る
        let rest = composingInput.eraseLast(
            romaji: rawRomajiInput, kana: composedHiragana, converter: romajiConverter, commaPeriod: usesCommaPeriod
        )
        rawRomajiInput = rest.romaji
        composedHiragana = rest.result.kana
        isDirectInputMode = rest.result.isDirect
        updateComposingMarkedText(client: client)
        scheduleSuggest(client: client)
        return true
    }
}
