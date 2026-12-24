import CryptoKit
import Foundation

struct DownloadableDictConfig {
    let id: String
    let displayName: String
    let downloadURL: URL
    let fileName: String
    let encoding: String  // "eucjp" or "utf8"
    let sha256: String

    /// ダウンロードしたファイルが想定した内容か。エラーページなどを辞書として保存しないために確かめる。
    func matches(_ data: Data) -> Bool {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == sha256
    }
}

// 版を変えるときは、downloadURL と sha256 を一緒に変える。
let predefinedDownloadableDicts: [DownloadableDictConfig] = [
    DownloadableDictConfig(
        id: "skk-jisyo-l",
        displayName: "SKK-JISYO.L",
        downloadURL: URL(
            string: "https://raw.githubusercontent.com/skk-dev/dict/0a164e6b990c5eb5b59eb7d8789f08865dc2f644/SKK-JISYO.L"
        )!,
        fileName: "SKK-JISYO.L",
        encoding: "eucjp",
        sha256: "c791f578d1b4040fce282db29bc22b2cc7ea46f83e269fab2e0fa779e2967e40"
    ),
    DownloadableDictConfig(
        id: "neologd",
        displayName: "SKK-JISYO.neologd",
        downloadURL: URL(
            string: "https://github.com/tokuhirom/skk-jisyo-neologd/releases/download/20200910-a/SKK-JISYO.neologd"
        )!,
        fileName: "SKK-JISYO.neologd",
        encoding: "eucjp",
        sha256: "d35844d2428f959af3e4a0c33509b06fe26bb3b4815b278c13dcb19ffffaed22"
    )
]
