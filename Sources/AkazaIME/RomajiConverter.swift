import Foundation

enum ConversionResult {
    case pending(String)
    case converted(String)
    case passthrough(Character)
}

class RomajiConverter {
    private(set) var mapping: [String: String] = [:]
    private var prefixes: Set<String> = []
    private var buffer: String = ""
    /// 最後にかなにしたか、そのまま通したローマ字の長さ。「げ」(ge) なら 2
    private(set) var lastUnitLength = 0
    /// かなになる、2 文字以上のローマ字と、その長さ
    private(set) var kanaKeys: Set<String> = []
    private(set) var kanaKeyLengths: Set<Int> = []

    var pendingRomaji: String { buffer }

    init(tableName: String = "default") {
        loadMapping(tableName: tableName)
    }

    func reload(tableName: String) {
        mapping = [:]
        prefixes = []
        buffer = ""
        loadMapping(tableName: tableName)
    }

    private func loadMapping(tableName: String) {
        guard let resolved = resolveMapping(tableName: tableName) else {
            NSLog("AkazaIME: Failed to load romkan table: \(tableName)")
            return
        }
        mapping = resolved
        // かな入力の「/」（め）のように、記号以外に使うキーは変えない
        for (key, symbol) in Settings.shared.symbolStyle.overrides where ["「", "」", "・"].contains(resolved[key]) {
            mapping[key] = symbol
        }
        buildPrefixes()
        NSLog("AkazaIME: Loaded \(mapping.count) romaji mappings from \(tableName)")
    }

    // 継承チェーンを再帰的に解決して最終的なマッピングを返す
    private func resolveMapping(tableName: String) -> [String: String]? {
        guard let data = loadFile(tableName: tableName) else { return nil }

        // 新形式 JSON: {"name": "...", "mapping": {...}, "extends": "..."}
        if let config = try? JSONDecoder().decode(RomKanConfig.self, from: data) {
            var base: [String: String] = [:]
            if let parentName = config.extends {
                base = resolveMapping(tableName: parentName) ?? [:]
            }
            if let mappingOverrides = config.mapping {
                for (key, value) in mappingOverrides {
                    if let value = value {
                        base[key] = value
                    } else {
                        base.removeValue(forKey: key)
                    }
                }
            }
            return base
        }

        // 旧形式 JSON: {"key": "value", ...}
        if let dict = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
            return dict
        }

        NSLog("AkazaIME: romkan/\(tableName).json is not a valid mapping")
        return nil
    }

    private func loadFile(tableName: String) -> Data? {
        guard let path = Self.tablePath(tableName) else { return nil }
        return FileManager.default.contents(atPath: path)
    }

    /// ローマ字テーブルを置いてあるディレクトリ。テストでは、リポジトリにあるものを使う
    static var tableDirectory = Bundle.main.resourcePath.map { ($0 as NSString).appendingPathComponent("romkan") }

    /// ローマ字テーブルのファイルのパス。ファイルがなければ nil
    static func tablePath(_ tableName: String) -> String? {
        guard let directory = tableDirectory else { return nil }
        let path = (directory as NSString).appendingPathComponent("\(tableName).json")
        return FileManager.default.fileExists(atPath: path) ? path : nil
    }

    private func buildPrefixes() {
        prefixes.removeAll()
        for key in mapping.keys {
            for length in 1..<key.count {
                let prefix = String(key.prefix(length))
                prefixes.insert(prefix)
            }
        }
        // 「zj」は「↓」
        kanaKeys = Set(mapping.filter { key, kana in
            key.utf8.count > 1 && key.utf8.first.isLower
                && kana.unicodeScalars.first.map { ("ぁ"..."ん").contains($0) } ?? false
        }.keys)
        kanaKeyLengths = Set(kanaKeys.map(\.utf8.count))
    }

    /// `prefix` で始まるキーがあるか
    func hasKey(startingWith prefix: String) -> Bool {
        isPrefix(prefix) || hasExactMatch(prefix)
    }

    private func hasExactMatch(_ key: String) -> Bool {
        mapping[key] != nil
    }

    private func isPrefix(_ key: String) -> Bool {
        prefixes.contains(key)
    }

    func feed(_ character: Character) -> [ConversionResult] {
        var results: [ConversionResult] = []
        buffer.append(character)

        while !buffer.isEmpty {
            let exact = hasExactMatch(buffer)
            let prefix = isPrefix(buffer)

            if exact && !prefix {
                // 完全一致かつプレフィックスでない → 変換確定
                results.append(.converted(mapping[buffer]!))
                lastUnitLength = buffer.count
                buffer = ""
                return results
            }

            if prefix {
                // より長いキーのプレフィクスである → 待機
                results.append(.pending(buffer))
                return results
            }

            if exact && prefix {
                // 完全一致かつプレフィックスでもある → 待機（次の文字で判断）
                results.append(.pending(buffer))
                return results
            }

            // 完全一致でもプレフィックスでもない → バックトラック
            if !backtrack(&results) {
                // バックトラックでもマッチしない → 先頭文字を passthrough
                let first = buffer.removeFirst()
                lastUnitLength = 1
                results.append(.passthrough(first))
            }
        }

        return results
    }

    private func backtrack(_ results: inout [ConversionResult]) -> Bool {
        // 先頭から最長一致を探す
        for length in stride(from: buffer.count - 1, through: 1, by: -1) {
            let candidate = String(buffer.prefix(length))
            if let converted = mapping[candidate] {
                results.append(.converted(converted))
                lastUnitLength = length
                buffer = String(buffer.dropFirst(length))
                return true
            }
        }
        return false
    }

    func flush() -> String? {
        guard !buffer.isEmpty else { return nil }
        lastUnitLength = buffer.count
        defer { buffer = "" }
        // 「う」に濁点が続くかもしれないときのように、続きを待っていたキーを、そこまでのかなに決める
        if let kana = mapping[buffer] { return kana }
        // "n" が表になくても「ん」にする
        return buffer == "n" ? "ん" : buffer
    }

    /// かなにせず、そのまま入力する。
    func pass(_ character: Character) -> String {
        let text = (flush() ?? "") + String(character)
        lastUnitLength = 1
        return text
    }

    func clear() {
        buffer = ""
    }

    func setBuffer(_ newBuffer: String) {
        buffer = newBuffer
    }
}

// MARK: - JSON形式

private struct RomKanConfig: Decodable {
    let name: String?
    let description: String?
    let extends: String?
    let mapping: [String: String?]?
}
