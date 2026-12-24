import XCTest
@testable import AkazaIME

final class DownloadableDictConfigTests: XCTestCase {
    private let config = DownloadableDictConfig(
        id: "test",
        displayName: "test",
        downloadURL: URL(string: "https://example.com/dict")!,
        fileName: "dict",
        encoding: "utf8",
        sha256: "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
    )

    func testMatchesExpectedContent() {
        XCTAssertTrue(config.matches(Data("hello".utf8)))
    }

    func testRejectsOtherContent() {
        XCTAssertFalse(config.matches(Data("404: Not Found".utf8)))
    }
}
