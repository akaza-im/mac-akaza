import Cocoa
import InputMethodKit

// MARK: - 変換の準備中の動作

// 準備中もひらがなの入力と確定はできる。変換とサジェストは akaza-server に送らず、準備ができてから行う。
// 送ると、準備ができたあとに古いリクエストから順に処理されて、変換が遅れる。
extension AkazaInputController {
    private static let loadingNotice = "Akaza: 辞書を準備中…"

    /// 準備中なら、お知らせを出して、準備ができてから変換する。
    func startConversionWhenReady(yomi: String, client: any IMKTextInput) {
        guard !ServerReadiness.shared.isReady else {
            startConversion(yomi: yomi, client: client)
            return
        }

        actionWhenServerReady = { [weak self] in
            guard let self = self else { return }
            Self.candidateWindow.hide()
            self.startConversion(yomi: yomi, client: client)
        }

        var lineHeightRect = NSRect.zero
        client.attributes(forCharacterIndex: 0, lineHeightRectangle: &lineHeightRect)
        Self.candidateWindow.showNotice(Self.loadingNotice, cursorRect: lineHeightRect)
    }

    func postponeSuggest(client: any IMKTextInput) {
        latestSuggestYomi = nil
        Self.candidateWindow.hide()
        actionWhenServerReady = { [weak self] in
            self?.scheduleSuggest(client: client)
        }
    }

    @objc func handleServerDidBecomeReady() {
        guard let action = actionWhenServerReady else { return }
        actionWhenServerReady = nil
        // 待っている間に確定や取り消しをしたか、F6〜F10 で文字種を変えていたら、何もしない
        guard case .composing = inputState, functionKeyState == nil, !composedHiragana.isEmpty else { return }
        action()
    }
}
