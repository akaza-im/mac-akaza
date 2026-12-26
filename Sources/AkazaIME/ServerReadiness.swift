import Foundation

extension Notification.Name {
    static let akazaServerDidBecomeReady = Notification.Name("AkazaIMEServerDidBecomeReady")
}

/// akaza-server が変換できる状態かどうか。メインスレッドから使うこと。
///
/// 辞書やモデルが変わったあとの起動では、akaza-server は辞書キャッシュを作り終えるまで数秒間応答しない。
/// 初回起動時は、その前に辞書のダウンロードも待つ。
final class ServerReadiness {
    static let shared = ServerReadiness()

    private(set) var isReady = false

    func markNotReady() {
        isReady = false
    }

    func markReady() {
        guard !isReady else { return }
        isReady = true
        NotificationCenter.default.post(name: .akazaServerDidBecomeReady, object: self)
    }
}
