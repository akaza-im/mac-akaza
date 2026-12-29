import Cocoa
import InputMethodKit

// MARK: - ローマ字の打ち間違いの補正

// 直し方は akaza-server (libakaza) が決める。ここでは打ったローマ字を渡し、直した結果を取り消せるようにする。
extension AkazaInputController {
    /// akaza-server に渡すローマ字。直さずに変換するときは nil を返す。
    func typedRomaji(_ romaji: String, yomi: String) -> TypedRomaji? {
        guard Settings.shared.correctTypos, yomi != uncorrectedYomi,
              let tablePath = RomajiConverter.tablePath(Settings.shared.romkanTable) else { return nil }
        return TypedRomaji(
            romaji: romaji, tablePath: tablePath, commaPeriod: Settings.shared.punctuationStyle == .commaPeriod
        )
    }

    /// サジェストの読みには、まだかなになっていないローマ字を含めないので、その分を除いて渡す。
    func typedRomajiForSuggest(yomi: String) -> TypedRomaji? {
        // 「ありg」のように英字で終わるときは、続きを打つと直し方が変わるので、まだ直さない
        guard let last = yomi.last, !(last.isASCII && last.isLetter) else { return nil }
        return typedRomaji(String(rawRomajiInput.dropLast(romajiConverter.pendingRomaji.count)), yomi: yomi)
    }

    /// 打ち間違いを直した変換をやめて、打ったとおりの入力に戻す。
    func revertCorrection(_ correction: AppliedCorrection, client: any IMKTextInput) -> Bool {
        uncorrectedYomi = correction.typedHiragana
        composedHiragana = correction.typedHiragana
        inputState = .composing
        clearInputHistory()
        Self.candidateWindow.hide()
        updateComposingMarkedText(client: client)
        return true
    }
}
