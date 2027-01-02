import Foundation

struct SuggestSession {
    let originalHiragana: String
    let paths: [KBestPath]
    var selectedPathIndex: Int = 0
    /// Tab や矢印で選ぶ操作をしたか
    private var isPathChosen = false

    init(originalHiragana: String, paths: [KBestPath]) {
        self.originalHiragana = originalHiragana
        self.paths = paths
        // 「:eyes:」と閉じたら、絵文字を選んだものとして扱う
        isPathChosen = paths.first?.emoji?.closed ?? false
    }

    /// 選んでいる絵文字。先頭に出ているだけで、選ぶ操作をしていなければ nil
    var chosenEmoji: EmojiShortcode? {
        guard isPathChosen, selectedPathIndex < paths.count else { return nil }
        return paths[selectedPathIndex].emoji
    }

    /// 選ぶのをやめて、打ったとおりの入力に戻す。
    mutating func cancelChoice() {
        selectedPathIndex = 0
        isPathChosen = false
    }

    var displayText: String {
        guard selectedPathIndex < paths.count else { return originalHiragana }
        return Self.displayText(for: paths[selectedPathIndex])
    }

    var selectedCandidates: [(surface: String, yomi: String)] {
        guard selectedPathIndex < paths.count else { return [] }
        let path = paths[selectedPathIndex]
        return path.segments.compactMap { candidates in
            guard let first = candidates.first else { return nil }
            return (surface: first.surface, yomi: first.yomi)
        }
    }

    var displayTexts: [String] {
        distinctPathProjection.displayedElements.map(label(for:))
    }

    var selectedDisplayIndex: Int {
        distinctPathProjection.displayIndex(forRawIndex: selectedPathIndex)
    }

    mutating func nextPath() {
        if !isPathChosen, selectedPathIndex == 0, paths.first?.emoji != nil {
            // 先頭の絵文字は選ばれているように見えるので、次に進まずにそれを選ぶ
            isPathChosen = true
            return
        }
        moveDisplayedPath(offset: 1)
    }

    mutating func previousPath() {
        moveDisplayedPath(offset: -1)
    }

    func toConversionSession() -> ConversionSession {
        guard selectedPathIndex < paths.count else {
            return ConversionSession(originalHiragana: originalHiragana, clauses: [])
        }
        return ConversionSession(typedHiragana: originalHiragana, path: paths[selectedPathIndex])
    }

    private static func displayText(for path: KBestPath) -> String {
        path.segments.map { candidates in
            candidates.first?.surface ?? ""
        }.joined()
    }

    /// 打ち間違いを直した変換結果には、直す前と後の読みを添える。
    private func label(for path: KBestPath) -> String {
        let text = Self.displayText(for: path)
        if let emoji = path.emoji { return "\(text) :\(emoji.shortcode):" }
        guard let correction = path.correction else { return text }
        return "\(text)（補正: \(originalHiragana) → \(correction.yomi)）"
    }

    private var distinctPathProjection: DistinctDisplayProjection<KBestPath> {
        DistinctDisplayProjection(elements: paths, key: label(for:))
    }

    private mutating func moveDisplayedPath(offset: Int) {
        let projection = distinctPathProjection
        guard !projection.isEmpty else { return }

        let count = projection.displayedElements.count
        let nextDisplayIndex = (selectedDisplayIndex + offset + count) % count
        guard let rawIndex = projection.rawIndex(forDisplayIndex: nextDisplayIndex) else { return }
        selectedPathIndex = rawIndex
        isPathChosen = true
    }
}
