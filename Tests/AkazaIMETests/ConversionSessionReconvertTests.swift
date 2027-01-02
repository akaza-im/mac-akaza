import XCTest

@testable import AkazaIME

/// 学習した内容を忘れて変換し直したときに、区切りと選択を引き継ぐことを確かめる。
final class ConversionSessionReconvertTests: XCTestCase {
    private let watashi = [candidate("私", "わたし"), candidate("渡し", "わたし")]
    private let kisha = [candidate("汽車", "きしゃ"), candidate("記者", "きしゃ")]

    func testKeepsSelectionInOtherClauses() throws {
        var session = ConversionSession(originalHiragana: "わたしきしゃ", clauses: [watashi, kisha])
        session.selectedCandidateIndices = [1, 0]
        session.focusedClauseIndex = 1

        // 候補の順が変わっても、ほかの文節では同じ表記を選び続ける
        let paths = [path([Array(watashi.reversed()), Array(kisha.reversed())])]
        let result = try XCTUnwrap(session.reconverted(with: paths, resetClauseIndex: 1))
        XCTAssertEqual(result.committedText, "渡し記者")
        XCTAssertEqual(result.selectedCandidateIndices, [0, 0])
        XCTAssertEqual(result.focusedClauseIndex, 1)
    }

    func testPrefersSameSegmentation() throws {
        let session = ConversionSession(originalHiragana: "わたしきしゃ", clauses: [watashi, kisha])
        let other = path([[candidate("渡し記者", "わたしきしゃ")]])
        let result = try XCTUnwrap(session.reconverted(with: [other, path([watashi, kisha])], resetClauseIndex: 0))
        XCTAssertEqual(result.clauses.count, 2)
    }

    func testStartsOverWhenSegmentationIsGone() throws {
        var session = ConversionSession(originalHiragana: "わたしきしゃ", clauses: [watashi, kisha])
        session.focusedClauseIndex = 1
        let other = path([[candidate("渡し記者", "わたしきしゃ")]])
        let result = try XCTUnwrap(session.reconverted(with: [other], resetClauseIndex: 1))
        XCTAssertEqual(result.committedText, "渡し記者")
        XCTAssertEqual(result.focusedClauseIndex, 0)

        XCTAssertNil(session.reconverted(with: [], resetClauseIndex: 1))
    }
}

private func candidate(_ surface: String, _ yomi: String) -> ConvertCandidate {
    ConvertCandidate(surface: surface, yomi: yomi, cost: 0)
}

private func path(_ segments: [[ConvertCandidate]]) -> KBestPath {
    KBestPath(segments: segments, cost: 0)
}
