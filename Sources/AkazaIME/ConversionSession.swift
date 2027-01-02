import Foundation

enum InputState {
    case composing
    case suggesting(SuggestSession)
    case converting(ConversionSession)
}

struct AppliedCorrection: Equatable {
    /// 打ったとおりの読み
    let typedHiragana: String
    /// 直したローマ字
    let romaji: String
}

struct ConversionSession {
    let originalHiragana: String
    let clauses: [[ConvertCandidate]]
    var focusedClauseIndex: Int = 0
    var selectedCandidateIndices: [Int]
    /// 文節の長さを変えて変換したときの区切り。変えていなければ nil
    let forceRanges: [[Int]]?
    /// 打ち間違いを直して変換していれば、直す前と後の入力。このとき originalHiragana は直した後の読み
    let correction: AppliedCorrection?
    /// 最後の文節が絵文字か。その文節の読みは、ひらがなではなく打った「:eyes」
    let hasEmoji: Bool
    /// 変換した直後で、まだ候補や文節を選ぶ操作をしていないか
    var isJustConverted = false

    init(
        originalHiragana: String, clauses: [[ConvertCandidate]], forceRanges: [[Int]]? = nil,
        correction: AppliedCorrection? = nil, hasEmoji: Bool = false
    ) {
        self.originalHiragana = originalHiragana
        self.clauses = clauses
        self.forceRanges = forceRanges
        self.correction = correction
        self.hasEmoji = hasEmoji
        self.selectedCandidateIndices = Array(repeating: 0, count: clauses.count)
    }

    /// 打ったとおりの読み typedHiragana から求めた path で、変換を始める。
    init(typedHiragana: String, path: KBestPath) {
        self.init(
            originalHiragana: path.correction?.yomi ?? typedHiragana,
            clauses: path.segments,
            correction: path.correction.map {
                AppliedCorrection(typedHiragana: typedHiragana, romaji: $0.romaji)
            },
            hasEmoji: path.emoji != nil
        )
        isJustConverted = true
    }

    var selectedCandidates: [(surface: String, yomi: String)] {
        clauses.enumerated().compactMap { index, candidates in
            guard !candidates.isEmpty else { return nil }
            let candidate = candidates[selectedCandidateIndices[index]]
            return (surface: candidate.surface, yomi: candidate.yomi)
        }
    }

    /// 学習する語。絵文字は読みがひらがなではなく、学習しても変換に使えないので除く
    var learnableCandidates: [(surface: String, yomi: String)] {
        hasEmoji ? Array(selectedCandidates.dropLast()) : selectedCandidates
    }

    var committedText: String {
        clauses.enumerated().map { index, candidates in
            guard !candidates.isEmpty else { return "" }
            return candidates[selectedCandidateIndices[index]].surface
        }.joined()
    }

    var focusedCandidates: [ConvertCandidate] {
        guard focusedClauseIndex < clauses.count else { return [] }
        return clauses[focusedClauseIndex]
    }

    var focusedDisplayCandidates: [ConvertCandidate] {
        focusedCandidateProjection.displayedElements
    }

    var focusedSelectedIndex: Int {
        guard focusedClauseIndex < selectedCandidateIndices.count else { return 0 }
        return selectedCandidateIndices[focusedClauseIndex]
    }

    var focusedDisplaySelectedIndex: Int {
        focusedCandidateProjection.displayIndex(forRawIndex: focusedSelectedIndex)
    }

    mutating func nextCandidate() {
        moveFocusedDisplayCandidate(offset: 1)
    }

    mutating func previousCandidate() {
        moveFocusedDisplayCandidate(offset: -1)
    }

    mutating func focusPreviousClause() {
        if focusedClauseIndex > 0 {
            focusedClauseIndex -= 1
        }
    }

    mutating func focusNextClause() {
        if focusedClauseIndex < clauses.count - 1 {
            focusedClauseIndex += 1
        }
    }

    mutating func selectDisplayedCandidate(at displayIndex: Int) -> Bool {
        guard let rawIndex = focusedCandidateProjection.rawIndex(forDisplayIndex: displayIndex) else {
            return false
        }
        selectedCandidateIndices[focusedClauseIndex] = rawIndex
        return true
    }

    /// 選択中の文節で選んでいる候補
    var focusedCandidate: ConvertCandidate? {
        let candidates = focusedCandidates
        guard focusedSelectedIndex < candidates.count else { return nil }
        return candidates[focusedSelectedIndex]
    }

    /// 学習データが変わったあとに変換し直した結果で、候補を入れ替える。
    ///
    /// 文節の区切りとほかの文節で選んだ候補は、できるだけ残す。
    /// resetClauseIndex の文節は、第 1 候補に戻す。
    func reconverted(with paths: [KBestPath], resetClauseIndex: Int) -> ConversionSession? {
        let samePath = paths.first { path in
            path.segments.map { $0.first?.yomi ?? "" } == clauseYomis && (path.emoji != nil) == hasEmoji
        }
        guard let path = samePath ?? paths.first, !path.segments.isEmpty else { return nil }
        let clauses = path.segments

        var session = ConversionSession(
            originalHiragana: originalHiragana, clauses: clauses, forceRanges: forceRanges,
            correction: correction, hasEmoji: path.emoji != nil
        )
        guard samePath != nil else { return session }
        session.focusedClauseIndex = focusedClauseIndex
        for (index, candidates) in clauses.enumerated() where index != resetClauseIndex && !candidates.isEmpty {
            let surface = self.clauses[index][selectedCandidateIndices[index]].surface
            session.selectedCandidateIndices[index] = candidates.firstIndex { $0.surface == surface } ?? 0
        }
        return session
    }

    // MARK: - Clause boundary manipulation

    var clauseYomis: [String] {
        clauses.map { candidates in
            candidates.first?.yomi ?? ""
        }
    }

    /// 現在の文節を右に1文字伸ばした場合の yomi と force_ranges を返す
    func forceRangesForExtendRight() -> (String, [[Int]])? {
        // 絵文字の文節は、読みの範囲と合わない
        guard !hasEmoji else { return nil }
        let yomis = clauseYomis
        // 最後の文節では次の文節がないので伸ばせない
        guard focusedClauseIndex < yomis.count - 1 else { return nil }

        let nextYomi = yomis[focusedClauseIndex + 1]
        guard !nextYomi.isEmpty else { return nil }

        // 次の文節の先頭1文字を現在の文節に移す
        let firstChar = String(nextYomi.prefix(1))
        let remaining = String(nextYomi.dropFirst())

        var newYomis = yomis
        newYomis[focusedClauseIndex] += firstChar
        if remaining.isEmpty {
            newYomis.remove(at: focusedClauseIndex + 1)
        } else {
            newYomis[focusedClauseIndex + 1] = remaining
        }

        return (originalHiragana, buildForceRanges(newYomis))
    }

    /// 現在の文節を左に1文字縮めた場合の yomi と force_ranges を返す
    func forceRangesForExtendLeft() -> (String, [[Int]])? {
        guard !hasEmoji else { return nil }
        let yomis = clauseYomis
        let currentYomi = yomis[focusedClauseIndex]

        // 1文字しかない文節は縮められない
        guard currentYomi.count > 1 else { return nil }
        // 最後の文節では次の文節に文字を渡せない
        guard focusedClauseIndex < yomis.count - 1 else { return nil }

        // 現在の文節の末尾1文字を次の文節の先頭に移す
        let lastChar = String(currentYomi.suffix(1))
        let shortened = String(currentYomi.dropLast())

        var newYomis = yomis
        newYomis[focusedClauseIndex] = shortened
        newYomis[focusedClauseIndex + 1] = lastChar + newYomis[focusedClauseIndex + 1]

        return (originalHiragana, buildForceRanges(newYomis))
    }

    private func buildForceRanges(_ yomis: [String]) -> [[Int]] {
        var ranges: [[Int]] = []
        var byteOffset = 0
        for yomi in yomis {
            let byteCount = yomi.utf8.count
            ranges.append([byteOffset, byteOffset + byteCount])
            byteOffset += byteCount
        }
        return ranges
    }

    private var focusedCandidateProjection: DistinctDisplayProjection<ConvertCandidate> {
        DistinctDisplayProjection(elements: focusedCandidates) { $0.surface }
    }

    private mutating func moveFocusedDisplayCandidate(offset: Int) {
        let projection = focusedCandidateProjection
        guard !projection.isEmpty else { return }

        let count = projection.displayedElements.count
        let nextDisplayIndex = (focusedDisplaySelectedIndex + offset + count) % count
        guard let rawIndex = projection.rawIndex(forDisplayIndex: nextDisplayIndex) else { return }
        selectedCandidateIndices[focusedClauseIndex] = rawIndex
    }
}
