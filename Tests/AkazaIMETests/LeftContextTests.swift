import XCTest

@testable import AkazaIME

final class LeftContextTests: XCTestCase {
    func testKeepsLastTwoWordsAcrossCommits() {
        var context = LeftContext()
        context.push([word("私")])
        context.push([word("の")])
        XCTAssertEqual(surfaces(context), ["私", "の"])

        context.push([word("名前"), word("は"), word("中野")])
        XCTAssertEqual(surfaces(context), ["は", "中野"])
    }

    func testIgnoresEmptySurface() {
        var context = LeftContext()
        context.push([word("私"), word("")])
        XCTAssertEqual(surfaces(context), ["私"])
    }

    func testForget() {
        var context = LeftContext()
        context.push([word("私"), word("の")])
        context.forget(word("名前"))
        XCTAssertEqual(surfaces(context), ["私", "の"])
        context.forget(word("私"))
        XCTAssertEqual(surfaces(context), ["の"])

        context.push([word("名前")])
        context.forget(word("名前"))
        XCTAssertTrue(context.words.isEmpty)
    }

    func testClear() {
        var context = LeftContext()
        context.push([word("私")])
        context.clear()
        XCTAssertTrue(context.words.isEmpty)
    }

    private func word(_ surface: String) -> LeftContext.Word {
        (surface: surface, yomi: surface)
    }

    private func surfaces(_ context: LeftContext) -> [String] {
        context.words.map(\.surface)
    }
}
