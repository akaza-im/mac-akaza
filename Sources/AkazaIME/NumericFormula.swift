// 「x=10」「1/y=x」のような式を見分ける規則。NumericInput.swift と同じく、libakaza の romkan.rs に合わせてある。

/// 2 文字以上のローマ字でかなになる並びで始まるか
typealias StartsWithKana = (RomajiText) -> Bool

extension NumericInput {
    /// 式のすぐあとに続く助詞など
    private static let wordsAfterFormula = [
        "janai", "mataha", "igai", "nandesu", "tteiu", "no", "to", "de", "ni", "wo", "ha", "ga", "mo",
        "ka", "da", "nara", "nanode", "naru", "made", "yori", "shita", "sita", "deshita", "aruiha",
        "oyobi"
    ]
    /// 「x=a」「x=2a」のように、母音の変数が語の一部と紛らわしいときに、変数のあとの語とみなすもの
    private static let wordsAfterShortFormula = [
        "notoki", "desu", "dearu", "nara", "toiu", "tteiu", "toshite", "dakara", "dattara", "janai",
        "nandesu", "mataha", "nitsuite", "igainotoki", "wo", "aruiha", "oyobi", "mosiku", "moshiku"
    ]
    private static let comparators = ["<=", ">=", "==", "!=", "=", "<", ">"]

    /// 式の変数 1 文字のあとで、式を終えられるか。`before` は変数の前の演算子で、「2y」のような係数の
    /// あとでは nil
    private static func canEnd(
        withVariable variable: UInt8, before: UInt8?, rest: RomajiText, isKana: StartsWithKana
    ) -> Bool {
        guard let next = rest.first else { return true }
        // 「x=a-puru」(アープル) の「a」
        guard next.isAlphanumeric else { return !next.isOne(of: "-") }
        let startsWord = next.isVowel || isKana(rest)
        // 「xi」は「ぃ」で、語の先頭には来ない
        if variable.isOne(of: "x") && startsWord { return true }
        if variable.isVowel && (before == nil || before.isOne(of: "=")) {
            // 「x=3ika」は「3 以下」、「x=ano」は「あの」
            // 「akatu」だけでは変数の「a」とわからないので、「akatux<」のように次の式まで見る
            let isBeforeFormula = ["katu", "katsu"].compactMap { rest.dropping(prefix: $0) }
                .contains { $0.first.isLower && $0.dropFirst().first.isOne(of: "=<>") }
            return isBeforeFormula || rest.hasAny(wordsAfterShortFormula)
        }
        // 「1+yigai」「1+ynandesu」のように、かなにならない英字。「3kmade」の「k」は単位の一部
        let canBeVariable = before != nil || variable.isOne(of: "abntyz") || next.isOne(of: "dj")
            || rest.has("mataha")
        let isUnconverted = variable.isOne(of: "n")
            // 「njanai」(んじゃない) で始まる語はない
            ? !next.isVowel && !next.isOne(of: "ny")
            : !variable.isVowel && !isKana([variable] + rest)
        return (canBeVariable && isUnconverted && startsWord) || startsWithWordAfterFormula(variable, rest)
    }

    /// 変数とつなげるとかなになるが、変数のあとの語とみなせるもの。「1+ano」「1+tto」「1+xigai」
    private static func startsWithWordAfterFormula(_ variable: UInt8, _ rest: RomajiText) -> Bool {
        wordsAfterFormula.contains { word in
            guard rest.has(word) else { return false }
            switch word {
            // 「sha」「cha」「kyori」は別のかな
            case "ha": return !variable.isOne(of: "sc")
            case "yori": return variable.isOne(of: "xy")
            // 「x=1+ika」は「イカ」
            case "ka": return !variable.isOne(of: "i")
            // 「maruiha」(丸いは)、「moyobi」(も呼び) は、変数のあとの語ではない
            case "aruiha", "oyobi": return variable.isOne(of: "bxyz")
            // 「x=1+kigai」は「危害」
            case "igai": return variable.isVowel
            default: return true
            }
        }
    }

    /// 「pa-n=100」(パーン) の「n」のように、長音のあとの「ん」か
    private static func isNAfterLongVowel(_ head: RomajiText, _ letter: UInt8) -> Bool {
        letter.isOne(of: "n") && head.last.isOne(of: "-")
            && head.dropLast().last.isVowel && head.dropLast(2).last.isAlphabetic
    }

    /// 「1.5」「1,000」「1e-3」の長さ
    private static func numberLength(_ text: RomajiText) -> Int {
        var rest = text
        while let first = rest.first {
            let next = rest.dropFirst()
            let isSeparator = first.isOne(of: ",") && rest.count < text.count && next.count >= 3
                && next.prefix(3).allSatisfy(\.isDigit)
            guard first.isDigit || isSeparator || (first.isOne(of: ".") && next.first.isDigit) else { break }
            rest = next
        }
        if rest.count < text.count, let exponent = rest.dropping(prefix: "e") {
            let digits = exponent.droppingFirst(of: "+-")
            if digits.first.isDigit { rest = digits.drop(while: \.isDigit) }
        }
        return text.count - rest.count
    }

    /// 式の項と、そこまでに見たもの
    private struct Term {
        /// 項の前の演算子
        var before: UInt8?
        /// ここまでに「=」などがあったか
        var hasComparator = false
        /// 「a-i」(アーイ) のように長音かもしれない並びがあったか
        var isLongVowel = false
    }

    /// 項の終わりになりうるところ。変数で終わるときは、その変数も返す
    private static func termEnds(_ term: RomajiText, number: Int) -> [(end: Int, variable: UInt8?)] {
        var ends: [(end: Int, variable: UInt8?)] = []
        let afterNumber = term.dropFirst(number)
        if number > 0 {
            ends.append((number, nil))
            // 「50kg=x」「5%=x」
            let unit = (units + ["%"])
                .filter { afterNumber.dropping(prefix: $0).map { !$0.first.isAlphanumeric } ?? false }
                .map(\.utf8.count).max()
            if let unit { ends.append((number + unit, nil)) }
        }
        if let letter = afterNumber.first, letter.isAlphabetic {
            ends.append((number + 1, letter))
            // 「x1」
            let index = afterNumber.dropFirst().count(while: \.isDigit)
            if number == 0 && index > 0 { ends.append((1 + index, nil)) }
        }
        return ends
    }

    /// 項のあとの演算子と、その長さ
    private static func operatorAfterTerm(_ rest: RomajiText, canMultiply: Bool) -> (kind: UInt8, length: Int)? {
        if let comparator = comparators.first(where: { rest.has($0) }) {
            return (UInt8(ascii: "="), comparator.utf8.count)
        }
        guard let first = rest.first else { return nil }
        if first.isOne(of: "+-*/^") { return (first, 1) }
        // 「(x+1)(x-1)」「2(x+1)」
        return first.isOne(of: "(") && canMultiply ? (UInt8(ascii: "*"), 0) : nil
    }

    /// 項から始まる `text` のうち、式とみなせる長さ。「1-y=x」「2y」「(x+1)*a」
    private static func formulaLength(_ text: RomajiText, _ state: Term, isKana: StartsWithKana) -> Int? {
        var term = text
        // 「f(x)」の「f(」
        if text.first.isAlphabetic && text.dropFirst().has("(") { term = text.dropFirst() }
        // 「(-2*y)」の符号。「|y|」は絶対値
        while term.first.isOne(of: "(|") { term = term.dropFirst().droppingFirst(of: "+-") }
        let number = numberLength(term)
        var longest: Int?
        for (end, variable) in termEnds(term, number: number) {
            let afterTerm = term.dropFirst(end)
            let rest = afterTerm.drop { $0.isOne(of: ")|") }
            let isClosed = rest.count < afterTerm.count
            // 先頭の変数だけでは式にならない
            let isEnd = isClosed || variable.map {
                canEnd(withVariable: $0, before: number == 0 ? state.before : nil, rest: rest, isKana: isKana)
            } ?? true
            if state.before != nil && isEnd && (state.hasComparator || !state.isLongVowel) {
                longest = max(longest ?? 0, text.count - rest.count)
            }
            guard let (kind, length) = operatorAfterTerm(rest, canMultiply: isClosed || variable == nil)
            else { continue }
            let next = rest.dropFirst(length).droppingFirst(of: "+-")
            var nextState = state
            nextState.before = kind
            nextState.hasComparator = state.hasComparator || kind.isOne(of: "=")
            nextState.isLongVowel = state.isLongVowel
                || (kind.isOne(of: "-/") && state.before == nil && number == 0 && variable.isVowel)
            if let formula = formulaLength(next, nextState, isKana: isKana) {
                longest = max(longest ?? 0, text.count - next.count + formula)
            }
        }
        return longest
    }

    /// 「x=1-y」「1/y=x」のような式の範囲。「=」の左右どちらかに、演算子や変数があるもの
    static func formulas(_ text: RomajiText, isKana: StartsWithKana) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        guard text.contains(where: { $0.isOne(of: "=<>") }) else { return ranges }
        for start in text.indices where start >= ranges.last?.upperBound ?? 0 {
            let head = text[..<start]
            guard canStartFormula(head, text[start...]) else { continue }
            let sign = text[start].isOne(of: "+-") ? 1 : 0
            // 「x=1-a,2-b」の「2-b」も右辺
            let isRightSide = head.last.isOne(of: "=<>")
                || (head.last.isOne(of: ",") && ranges.last.map { $0.upperBound + 1 == start } ?? false)
            guard let length = formulaLength(text[(start + sign)...], Term(), isKana: isKana) else { continue }
            let range = start..<(start + sign + length)
            if isRightSide || text[range].contains(where: { $0.isOne(of: "=<>") }) {
                ranges.append(range)
            }
        }
        return ranges
    }

    private static func canStartFormula(_ head: RomajiText, _ text: RomajiText) -> Bool {
        guard let first = text.first else { return false }
        if first.isOne(of: "(|") { return true }
        if first.isOne(of: ".") { return !head.last.isDigit && text.dropFirst().first.isDigit }
        // 「-x=3」
        if first.isOne(of: "+-") { return head.isEmpty || head.last.isOne(of: ",") }
        if first.isDigit { return !(head.last.isDigit || head.last.isOne(of: ".")) }
        guard first.isAlphabetic else { return false }
        // 「ataihax=10」は「値は x=10」
        return (!head.last.isAlphanumeric && !isNAfterLongVowel(head, first))
            || (!first.isOne(of: "aiueon") && head.last.isOne(of: "aiueon"))
    }

    /// 「x=10」「n-1」のような、式の変数 1 文字かどうか。`head` は変数の前、`tail` はあとのローマ字
    static func isVariable(_ head: RomajiText, _ variable: UInt8, _ tail: RomajiText) -> Bool {
        guard let symbol = tail.first, symbol.isOne(of: "=<>+*-/") || tail.has("!=") else { return false }
        // 「x<=10」「x!=3」のような 2 文字の演算子を先に調べる
        var value = ["<=", ">=", "==", "!="].lazy.compactMap { tail.dropping(prefix: $0) }.first ?? tail.dropFirst()
        value = value.droppingFirst(of: "+-")
        if let fraction = value.dropping(prefix: "."), fraction.first.isDigit { value = fraction }
        // 「y=x+1」「x+y=10」「x=y」。「a-i」は「あーい」なので、「-」のあとは数字だけ
        let isNextVariable = !symbol.isOne(of: "-") && value.first.isLower
            && !value.dropFirst().first.isAlphanumeric
        guard value.first.isDigit || isNextVariable else { return false }
        let isWordStart = !head.last.isAlphanumeric && !isNAfterLongVowel(head, variable)
        if symbol.isOne(of: "-/") {
            // 「a-3」は「あー3」。「a/i」は「あ・い」
            return isWordStart && !variable.isVowel && !(symbol.isOne(of: "/") && value.first.isVowel)
        }
        // 「ataihax=10」でも、子音のあとに「=」は来ない
        return isWordStart || (!variable.isOne(of: "aiueon") && head.last.isOne(of: "aiueon"))
    }
}
