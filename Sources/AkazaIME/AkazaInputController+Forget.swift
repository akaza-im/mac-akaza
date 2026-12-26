import Cocoa
import InputMethodKit

// MARK: - Forget the learned word (Control+delete during conversion)
extension AkazaInputController {
    /// 変換中の Control+delete か、Control+fn+delete かどうか。
    /// 0 キーの別表記を選んでいるときは、学習した候補を選んでいないので対象にしない。
    func isForgetCandidateEvent(_ event: NSEvent) -> Bool {
        guard case .converting = inputState,
              functionKeyState == nil, alternativeSelectionState == nil else { return false }
        let modifiers = event.modifierFlags.intersection([.control, .shift, .option, .command])
        // 51: delete (Backspace), 117: fn+delete (Forward Delete)
        return modifiers == .control && (event.keyCode == 51 || event.keyCode == 117)
    }

    /// 選んでいる候補について学習した内容を忘れ、変換し直す。
    func handleForgetCandidate(client: any IMKTextInput) -> Bool {
        guard case .converting(let session) = inputState,
              let candidate = session.focusedCandidate else { return true }

        akazaClient.forgetAsync(surface: candidate.surface, yomi: candidate.yomi) { [weak self] result in
            guard let self = self, let result = result else { return }
            if result.forgotten {
                self.leftContext.forget((surface: candidate.surface, yomi: candidate.yomi))
                self.convertAgain(session, client: client)
            } else if self.isConverting(session.originalHiragana) {
                self.showCandidateWindow(client: client, notice: "「\(candidate.surface)」は学習していません")
            }
        }
        return true
    }

    private func isConverting(_ hiragana: String) -> Bool {
        guard case .converting(let current) = inputState, alternativeSelectionState == nil else { return false }
        return current.originalHiragana == hiragana
    }

    private func convertAgain(_ session: ConversionSession, client: any IMKTextInput) {
        guard isConverting(session.originalHiragana) else { return }

        let apply: ([[[ConvertCandidate]]]) -> Void = { [weak self] paths in
            // 結果を待つ間に、確定したり文節の長さを変えたりしていたら使わない
            guard let self = self, self.isConverting(session.originalHiragana),
                  case .converting(let current) = self.inputState,
                  current.clauseYomis == session.clauseYomis,
                  let newSession = current.reconverted(with: paths, resetClauseIndex: session.focusedClauseIndex)
            else { return }
            self.inputState = .converting(newSession)
            self.updateConvertingMarkedText(client: client)
            self.updateConversionCandidateWindow(client: client, trigger: .conversionNavigation)
        }

        let yomi = session.originalHiragana
        if let forceRanges = session.forceRanges {
            akazaClient.convertAsync(yomi: yomi, forceRanges: forceRanges, context: leftContext) { result in
                apply(result.map { [$0] } ?? [])
            }
        } else {
            // サジェストで選んだ区切りも残せるように、複数の区切りから同じものを探す
            _ = akazaClient.convertKBestAsync(
                yomi: yomi, maxPaths: Self.reconvertMaxPaths, context: leftContext
            ) { paths in
                apply(paths?.map(\.segments) ?? [])
            }
        }
    }

    /// akaza-server の convert が比べる数 (CONVERT_K) と同じにして、先頭の結果をそろえる。
    private static let reconvertMaxPaths = 10
}
