/// 打ったローマ字を、1 文字 1 バイトで表したもの。ASCII でない文字は `RomajiText.other` にする。
///
/// 位置が元の文字列の何文字目かと一致するので、数字や記号を前後の文字で見分けるときに使う。
typealias RomajiText = ArraySlice<UInt8>

extension RomajiText {
    static let other: UInt8 = 0xFF

    init(romaji: String) {
        self = ArraySlice(romaji.map { $0.asciiValue ?? Self.other })
    }

    var string: String {
        String(map { Character(UnicodeScalar($0)) })
    }

    func has(_ prefix: String) -> Bool {
        starts(with: prefix.utf8)
    }

    func hasAny(_ prefixes: [String]) -> Bool {
        prefixes.contains { has($0) }
    }

    func ends(with suffix: String) -> Bool {
        dropping(suffix: suffix) != nil
    }

    /// prefix で始まっていれば、そのあとの部分
    func dropping(prefix: String) -> RomajiText? {
        has(prefix) ? dropFirst(prefix.utf8.count) : nil
    }

    /// suffix で終わっていれば、その前の部分
    func dropping(suffix: String) -> RomajiText? {
        let count = suffix.utf8.count
        guard self.count >= count, self.suffix(count).elementsEqual(suffix.utf8) else { return nil }
        return dropLast(count)
    }

    /// 先頭が characters のどれかなら 1 文字除く
    func droppingFirst(of characters: String) -> RomajiText {
        first.isOne(of: characters) ? dropFirst() : self
    }

    func droppingLast(of characters: String) -> RomajiText {
        last.isOne(of: characters) ? dropLast() : self
    }

    func trimmingSuffix(while predicate: (UInt8) -> Bool) -> RomajiText {
        var text = self
        while let last = text.last, predicate(last) { text.removeLast() }
        return text
    }

    /// 先頭から predicate を満たす文字の数
    func count(while predicate: (UInt8) -> Bool) -> Int {
        prefix(while: predicate).count
    }
}

extension UInt8 {
    var isDigit: Bool { (0x30...0x39).contains(self) }
    var isLower: Bool { (0x61...0x7A).contains(self) }
    var isUpper: Bool { (0x41...0x5A).contains(self) }
    var isAlphabetic: Bool { isLower || isUpper }
    var isAlphanumeric: Bool { isAlphabetic || isDigit }
    var isVowel: Bool { isOne(of: "aiueo") }

    func isOne(of characters: String) -> Bool {
        characters.utf8.contains(self)
    }
}

extension UInt8? {
    var isDigit: Bool { self?.isDigit ?? false }
    var isLower: Bool { self?.isLower ?? false }
    var isUpper: Bool { self?.isUpper ?? false }
    var isAlphabetic: Bool { self?.isAlphabetic ?? false }
    var isAlphanumeric: Bool { self?.isAlphanumeric ?? false }
    var isVowel: Bool { self?.isVowel ?? false }

    func isOne(of characters: String) -> Bool {
        self?.isOne(of: characters) ?? false
    }
}
