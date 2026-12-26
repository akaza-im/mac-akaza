import Foundation

/// 直前に確定した語。次の変換で、前の語とのつながりを使うために覚えておく。
///
/// 文の終わり（「。」など）で文脈を切る判断は akaza-server (libakaza) が行うので、ここでは確定した語をそのまま覚える。
/// akaza-server は全アプリで共用され、スリープ復帰時に再起動もするので、入力欄ごとの文脈はこちらで持つ。
struct LeftContext {
    typealias Word = (surface: String, yomi: String)

    /// 変換に使われるのは末尾の 2 語だけ
    private static let maxWords = 2

    /// 古い順
    private(set) var words: [Word] = []

    mutating func push(_ newWords: [Word]) {
        words = (words + newWords.filter { !$0.surface.isEmpty }).suffix(Self.maxWords)
    }

    /// word と、それより前の語を忘れる。
    ///
    /// 途中の語だけを抜くと、隣り合っていない語がつながって見えてしまうため。
    mutating func forget(_ word: Word) {
        guard let index = words.lastIndex(where: { $0 == word }) else { return }
        words.removeSubrange(...index)
    }

    mutating func clear() {
        words.removeAll()
    }
}
