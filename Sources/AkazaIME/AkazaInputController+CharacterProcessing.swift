import Cocoa

// MARK: - Character processing helpers

extension AkazaInputController {
    var usesCommaPeriod: Bool { Settings.shared.punctuationStyle == .commaPeriod }

    /// 打った文字を加え、入力の全体をかなにし直す。
    func processCharacter(_ char: Character, isKeypad: Bool) {
        composingInput.sync(
            romajiCount: rawRomajiInput.count, kana: composedHiragana,
            pendingRomaji: romajiConverter.pendingRomaji, isDirect: isDirectInputMode
        )
        saveInputSnapshot()
        rawRomajiInput.append(char)
        let result = composingInput.update(
            romaji: rawRomajiInput, isKeypad: isKeypad, converter: romajiConverter, commaPeriod: usesCommaPeriod
        )
        composedHiragana = result.kana
        isDirectInputMode = result.isDirect
    }
}
