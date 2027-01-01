// 数字に付けて打った記号や単位を見分ける規則。
//
// akaza の libakaza/src/romkan.rs と同じ規則で、関数の名前と順番もそろえてある。違いがあると、
// 読みが akaza-server の求めるものと合わず、ローマ字の打ち間違いの補正が働かなくなる。
// 規則の一覧は akaza の docs/src/internals/numeric-input.md にある。
// 同じ読みになることは Tests/data/romaji-yomi.tsv で確かめる。

enum NumericInput {
    /// 数字のあとに打ったとき、続きがローマ字になりそうでも英字のまま残す単位。
    ///
    /// 「g」「m」や、「10mman」(10 万) の打ち間違いと紛らわしい「mm」は入れない
    static let units = [
        "kg", "mg", "km", "cm", "ml", "kb", "mb", "gb", "tb", "hz", "px", "pt", "fps", "dpi", "bps",
        "kbps", "mbps", "gbps", "kcal", "mA", "mAh", "kA", "mV", "kV", "mW", "kW", "kWh", "MWh", "GWh",
        "Hz", "kHz", "MHz", "GHz", "THz", "kB", "KiB", "MiB", "GiB", "mL", "dL", "dB", "Pa", "hPa",
        "kPa", "MPa", "kbit", "Mbps", "Gbps"
    ]
    /// 「10km/h」のように、単位のあとの「/」に続く単位
    static let perUnits = [
        "h", "s", "m", "g", "l", "L", "d", "kg", "km", "cm", "mm", "mg", "ml", "mL", "dL", "min", "sec"
    ]
    /// 単位に続けて打つ語。「10km/hayai」の「h」は単位ではない
    private static let wordsAfterUnit = [
        "no", "wo", "ha", "ga", "ni", "de", "to", "mo", "ka", "kara", "made", "yori", "da", "ijou",
        "ika", "miman", "gurai", "kurai", "hodo", "nara"
    ]
    /// 助詞や「以上」などが続くときだけ単位とみなすもの。ローマ字の一部や打ち間違いと紛らわしい
    static let ambiguousUnits = ["mm", "g", "m", "l", "w", "v"]

    /// 「A4」「PS5」のような、大文字と数字の並びの長さ。なければ 0
    static func uppercaseCodeLength(_ text: RomajiText) -> Int {
        let letters = text.count(while: \.isUpper)
        let digits = text.dropFirst(letters).count(while: \.isDigit)
        return letters > 0 && digits > 0 ? letters + digits : 0
    }

    static func canFollowUnit(_ rest: RomajiText) -> Bool {
        !rest.first.isAlphabetic || rest.hasAny(wordsAfterUnit)
    }

    /// 「500gijou」の「ijou」のように、母音で始まり、前の単位と続けるとかなになってしまう語が続くか
    static func startsWithWordJoinedToUnit(_ rest: RomajiText) -> Bool {
        if rest.has("ijou") { return true }
        let particles = ["no", "ni", "de", "ha", "wo", "to", "mo", "ga", "da", "nara"]
        let isLimit = ["ika", "inai"].compactMap { rest.dropping(prefix: $0) }.contains {
            !$0.first.isAlphabetic || $0.hasAny(particles)
        }
        if isLimit { return true }
        // 「100gatari」(100g あたり)。「100gatarinai」は「100 が足りない」
        guard let next = rest.dropping(prefix: "atari") else { return false }
        return !next.hasAny(["na", "ma"])
    }

    /// 「ある」「あげる」「上がる」「余る」「与える」「合わせる」から、先頭の「a」を除いたもので始まるか。
    ///
    /// 「10mgagemasu」は「10mg あげます」で、「10m が」ではない。「1mgagennkai」(1m が限界) や
    /// 「1mgamarude」(1m がまるで) と区別するため、活用語尾まで見る
    static func startsWithVerbWithoutA(_ rest: RomajiText) -> Bool {
        // 「ルート」「累計」「留守」のほかは、「ru」で始まれば「ある」とみなす。「ruiha」は「あるいは」
        if rest.has("ru"), !rest.hasAny(["ru-", "rui", "rusu"]) || rest.has("ruiha") { return true }
        if rest.hasAny(["rima", "rina", "risou", "rieru", "reba", "rou", "tta", "tte", "wase"]) { return true }
        // 下一段活用の語尾
        let ichidan = ["ru", "ta", "te", "ma", "na", "re", "ra", "ro", "yo", "sa", "tu", "tsu", "zu"]
        let endings = [
            "ge": ichidan,
            "tae": ichidan,
            "ga": ["ru", "ri", "reba", "rou", "rana", "razu", "tta", "tte"],
            "ma": ["ri", "reba", "rana", "razu", "tta", "tte"]
        ]
        let isVerb = endings.contains { stem, endings in
            rest.dropping(prefix: stem)?.hasAny(endings) ?? false
        }
        return isVerb || startsWithAmaru(rest) || startsWithAri(rest)
    }

    /// 「まるで」「丸い」「丸 1 日」などのほかは、「maru」で始まれば「余る」とみなす
    private static func startsWithAmaru(_ rest: RomajiText) -> Bool {
        guard let next = rest.dropping(prefix: "maru") else { return false }
        let isOther = next.first.isDigit || next.hasAny([
            "-", "de", "i", "ku", "goto", "mi", "me", "ma", "ta", "ti", "chi", "tto", "kko", "kki",
            "naga", "nage", "noma", "nomi", "nouti", "nouchi", "da", "hada", "ya", "ara",
            "ann", "kaj", "kaz", "kari", "ko"
        ])
        // 「余るでしょう」「余るみたい」「余るくらい」「余るまで」「余るだけ」
        return !isOther || next.hasAny([
            "desho", "desyo", "mita", "kura", "made", "dake", "daro", "koto", "tame", "tabi", "mae"
        ])
    }

    /// 「10mgari」(あり)。「100mgari-do」は「100m がリード」
    private static func startsWithAri(_ rest: RomajiText) -> Bool {
        guard let next = rest.dropping(prefix: "ri") else { return false }
        return !(next.first.isAlphabetic || next.has("-"))
            || next.hasAny(["no", "to", "ka", "ko", "na", "dake", "hazu", "mono", "you", "ba"])
    }

    // MARK: - 負号

    /// 数と単位のあいだに入る位
    private static let magnitudes = ["mann", "man", "senn", "sen", "oku", "tyou", "chou"]
    /// 負の値になりやすい、かなで打つ単位
    private static let signedCounters = [
        "do", "enn", "en", "%", "pa-sento", "pa-sennto", "pointo", "poinnto", "tenn", "ten", "kenn", "ken"
    ]
    /// 「ガー」「モー」で終わるカタカナ語の、「-」の前までのローマ字。「-100円」が続いても長音にする
    private static let katakanaEndings = [
        "buroga", "finga", "finnga", "binega", "debaga", "esukimo", "eskimo"
    ]
    /// 語の先頭から打ったときだけ、カタカナ語とみなすもの。「将来が」「期待が」「受信が」と紛らわしい
    private static let katakanaWords = [
        "taiga", "shuga", "syuga", "toriga", "hanga", "hannga", "singa", "sinnga", "shinga", "shinnga",
        "jaga", "zyaga", "ringa", "rinnga", "reiga", "raiga"
    ]

    /// 助詞の「が」「も」のあとの「-」を負号とみなせるか。`tail` は「-」のあと。
    ///
    /// 「ハンバーガー3個」「タイガー5」と紛らわしいので、負の値になりやすい単位が続くときだけにする
    static func isMinusAfterGa(_ head: RomajiText, _ tail: RomajiText) -> Bool {
        guard tail.droppingFirst(of: ".").first.isDigit,
              ["ga", "mo"].contains(where: { head.dropping(suffix: $0)?.last.isOne(of: "aiueon") ?? false })
        else { return false }
        let isKatakana = katakanaEndings.contains { head.ends(with: $0) }
            || katakanaWords.compactMap { head.dropping(suffix: $0) }.contains { !$0.last.isAlphabetic }
        if isKatakana { return false }
        var unit = tail.drop { $0.isDigit || $0.isOne(of: ".,") }
        unit = magnitudes.lazy.compactMap { unit.dropping(prefix: $0) }.first ?? unit
        // 「-5m」。「-3mai」(3 枚) の「m」は単位ではない
        let isShortUnit = ambiguousUnits.compactMap { unit.dropping(prefix: $0) }
            .contains { !$0.first.isAlphabetic }
        return isShortUnit || unit.first.isUpper || unit.hasAny(units) || unit.hasAny(signedCounters)
    }

    /// 数のあとの単位まで含めて終わっているか。「-10mV」「5do」
    private static func endsWithQuantity(_ text: RomajiText) -> Bool {
        var head = text
        // 「-2m/s」「-2km/h」
        if let slash = text.lastIndex(of: UInt8(ascii: "/")) {
            let per = text[(slash + 1)...]
            if perUnits.contains(where: { per.elementsEqual($0.utf8) }) { head = text[..<slash] }
        }
        func endsWithNumber(_ head: RomajiText) -> Bool {
            head.last.isDigit
                || magnitudes.compactMap { head.dropping(suffix: $0) }.contains { $0.last.isDigit }
        }
        // 「-1.5V」のような大文字は、すべて単位とみなす
        return endsWithNumber(head.trimmingSuffix(while: \.isUpper))
            || (units + ambiguousUnits + signedCounters)
            .compactMap { head.dropping(suffix: $0) }.contains(where: endsWithNumber)
    }

    /// 続く「-」を長音ではなく負号とみなせるところかどうか。
    ///
    /// 「コーヒー3杯」「スーパー3階」と違い、助詞の「は」「を」のあとに長音は来ない
    static func canPrecedeMinus(_ head: RomajiText) -> Bool {
        guard let last = head.last else { return true }
        if last.isOne(of: "([=<>*+:~,") { return true }
        // 「気温は-5度」。「sha」「two」は別のかな
        let isParticle = ["ha", "wo"].compactMap { head.dropping(suffix: $0)?.last }
            .contains { $0.isOne(of: "aiueon") || $0.isDigit }
        // 「-5から-1まで」。「カラー1」と違い、数のあとにある
        return isParticle || (head.dropping(suffix: "kara").map(endsWithQuantity) ?? false)
    }
}
