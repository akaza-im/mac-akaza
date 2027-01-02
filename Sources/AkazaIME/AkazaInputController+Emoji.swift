import Cocoa
import InputMethodKit

// MARK: - 「:eyes」で入力する絵文字

// 当てはまる絵文字は akaza-server (libakaza) が探す。ここでは打ったローマ字を渡し、選んだ絵文字を表示して確定する。
extension AkazaInputController {
    /// 絵文字を探すために akaza-server に渡すローマ字。「:」を打っていなければ nil
    var emojiRomaji: String? {
        rawRomajiInput.contains(":") ? rawRomajiInput : nil
    }

    /// 絵文字を選ぶのをやめて、打ったとおりの表示に戻す。文字は消さない。
    func cancelChosenEmoji(client: any IMKTextInput) -> Bool {
        guard case .suggesting(var session) = inputState else { return false }
        session.cancelChoice()
        inputState = .suggesting(session)
        updateSuggestingMarkedText(client: client)
        showSuggestCandidateWindow(client: client)
        return true
    }
}
