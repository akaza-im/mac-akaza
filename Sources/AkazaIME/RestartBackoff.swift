import Foundation

/// 異常終了した akaza-server を起動し直すまでの待ち時間。
///
/// 起動してすぐに落ちることが続く間は、待ち時間を 1, 2, 4, 8, 15 秒と延ばす。
/// プロセスを起動できただけでは元に戻さない。辞書やモデルの読み込みで落ちることがあるため。
struct RestartBackoff {
    /// これより長く動いていたら、続けて落ちたとはみなさない
    static let stableUptime: TimeInterval = 60
    static let maxDelay: TimeInterval = 15

    private(set) var failureCount = 0

    /// 終了したプロセスが動いていた時間を渡し、次に起動するまでの待ち時間を求める。
    mutating func delay(afterUptime uptime: TimeInterval) -> TimeInterval {
        if uptime >= Self.stableUptime {
            failureCount = 0
        }
        let delay = min(pow(2.0, Double(failureCount)), Self.maxDelay)
        failureCount += 1
        return delay
    }

    mutating func reset() {
        failureCount = 0
    }
}
