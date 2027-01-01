import XCTest

@testable import AkazaIME

final class RestartBackoffTests: XCTestCase {
    func testDelayGrowsWhileServerKeepsCrashing() {
        var backoff = RestartBackoff()
        let delays = (0..<6).map { _ in backoff.delay(afterUptime: 0.5) }
        XCTAssertEqual(delays, [1, 2, 4, 8, 15, 15])
    }

    func testDelayStartsOverAfterStableRun() {
        var backoff = RestartBackoff()
        _ = backoff.delay(afterUptime: 0.5)
        _ = backoff.delay(afterUptime: 0.5)

        XCTAssertEqual(backoff.delay(afterUptime: RestartBackoff.stableUptime), 1)
        XCTAssertEqual(backoff.delay(afterUptime: 0.5), 2)
    }

    func testResetStartsOver() {
        var backoff = RestartBackoff()
        _ = backoff.delay(afterUptime: 0.5)
        backoff.reset()
        XCTAssertEqual(backoff.delay(afterUptime: 0.5), 1)
    }
}
