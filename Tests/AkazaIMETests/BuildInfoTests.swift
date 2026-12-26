import XCTest
@testable import AkazaIME

final class BuildInfoTests: XCTestCase {
    private let home = URL(fileURLWithPath: "/Users/test")

    func testIsDevReadsVariantKey() {
        XCTAssertTrue(BuildInfo.isDev(infoDictionary: ["AkazaBuildVariant": "dev"]))
        XCTAssertFalse(BuildInfo.isDev(infoDictionary: ["AkazaBuildVariant": "release"]))
        XCTAssertFalse(BuildInfo.isDev(infoDictionary: [:]))
    }

    func testReleaseUsesDefaultDataHome() {
        let url = BuildInfo.xdgDataHome(isDev: false, environment: [:], homeDirectory: home)
        XCTAssertEqual(url.path, "/Users/test/.local/share")
    }

    func testDevUsesSeparateDataHome() {
        let url = BuildInfo.xdgDataHome(isDev: true, environment: [:], homeDirectory: home)
        XCTAssertEqual(url.path, "/Users/test/.local/share/akaza-dev")
    }

    func testRespectsXdgDataHomeEnvironment() {
        let env = ["XDG_DATA_HOME": "/tmp/xdg"]
        XCTAssertEqual(
            BuildInfo.xdgDataHome(isDev: false, environment: env, homeDirectory: home).path, "/tmp/xdg")
        XCTAssertEqual(
            BuildInfo.xdgDataHome(isDev: true, environment: env, homeDirectory: home).path, "/tmp/xdg/akaza-dev")
    }

    func testCacheHomeSeparatedForDev() {
        XCTAssertEqual(BuildInfo.xdgCacheHome(isDev: false, environment: [:], homeDirectory: home).path,
                       "/Users/test/.cache")
        XCTAssertEqual(BuildInfo.xdgCacheHome(isDev: true, environment: [:], homeDirectory: home).path,
                       "/Users/test/.cache/akaza-dev")
        XCTAssertEqual(
            BuildInfo.xdgCacheHome(isDev: true, environment: ["XDG_CACHE_HOME": "/tmp/c"], homeDirectory: home).path,
            "/tmp/c/akaza-dev")
    }

    func testLogDirectorySeparatedForDev() {
        XCTAssertEqual(BuildInfo.logDirectory(isDev: false, homeDirectory: home).path,
                       "/Users/test/Library/Logs/AkazaIME")
        XCTAssertEqual(BuildInfo.logDirectory(isDev: true, homeDirectory: home).path,
                       "/Users/test/Library/Logs/AkazaIME-dev")
    }
}
