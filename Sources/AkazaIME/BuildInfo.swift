import Foundation

/// ビルドの種類 (release / dev) とバージョン情報。
///
/// `make install` で入れる開発ビルドは、配布版と同時にインストールしても衝突しないよう
/// bundle ID・入力モード ID・接続名を `AkazaDev` に差し替え、Info.plist に
/// `AkazaBuildVariant = dev` を入れている (`make bundle VARIANT=dev`)。
/// 学習データ・ユーザー辞書・辞書キャッシュも配布版とは別のディレクトリを使う。
enum BuildInfo {
    static let variantKey = "AkazaBuildVariant"

    static var isDev: Bool {
        isDev(infoDictionary: Bundle.main.infoDictionary ?? [:])
    }

    static func isDev(infoDictionary: [String: Any]) -> Bool {
        (infoDictionary[variantKey] as? String) == "dev"
    }

    /// CFBundleShortVersionString。release はタグ名、dev は `git describe` の結果。
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    /// "Akaza v2026.1219.0" / "Akaza Dev v2026.1219.0-3-gabcdef-dirty"
    static var displayString: String {
        "\(isDev ? "Akaza Dev" : "Akaza") \(version)"
    }

    /// akaza-server (libakaza) に渡す XDG_DATA_HOME。
    /// libakaza はこの下の `akaza/` に学習データ・暗号化キー・ユーザー辞書を置く。
    /// dev ビルドは `<XDG_DATA_HOME>/akaza-dev` を XDG_DATA_HOME として使い、配布版とデータを分ける。
    static func xdgDataHome(
        isDev: Bool = BuildInfo.isDev,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        let base = environment["XDG_DATA_HOME"].map { URL(fileURLWithPath: $0) }
            ?? homeDirectory.appendingPathComponent(".local/share")
        return isDev ? base.appendingPathComponent("akaza-dev") : base
    }

    /// akaza-server (libakaza) に渡す XDG_CACHE_HOME。
    /// libakaza はこの下の `akaza/` に辞書キャッシュ (lexicon.cache 等) を置く。
    /// キャッシュの有効性判定にはモデルのパスが含まれるため、共有すると配布版と開発ビルドが
    /// 互いのキャッシュを無効化して起動のたびに再構築が走る。dev ビルドは `<XDG_CACHE_HOME>/akaza-dev` を使う。
    static func xdgCacheHome(
        isDev: Bool = BuildInfo.isDev,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        let base = environment["XDG_CACHE_HOME"].map { URL(fileURLWithPath: $0) }
            ?? homeDirectory.appendingPathComponent(".cache")
        return isDev ? base.appendingPathComponent("akaza-dev") : base
    }

    /// AkazaIME 自身のログディレクトリ。
    static func logDirectory(
        isDev: Bool = BuildInfo.isDev,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        homeDirectory.appendingPathComponent(isDev ? "Library/Logs/AkazaIME-dev" : "Library/Logs/AkazaIME")
    }
}
