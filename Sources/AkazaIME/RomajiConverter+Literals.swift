// かなにせず、打ったとおりに残すところを決める。libakaza の RomKanConverter::literals と同じ規則。

extension RomajiConverter {
    /// 子音と母音を組み合わせるローマ字入力の表かどうか。かな入力や漢字直接入力では false になる
    var isRomaji: Bool { mapping["ka"] == "か" }

    /// 大文字で始まり、全体を英字のまま入力するローマ字かどうか。
    ///
    /// 「IME」や「Android」はそのまま入力し、「A4saizu」は「A4」のあとをかなにする。
    /// 「K8s」「I18n」のように、母音がなければかなではない。
    /// 「iPhone」のように、2 文字目から大文字のものも、そのまま入力する。
    func isLatinInput(_ text: RomajiText) -> Bool {
        let codeLength = NumericInput.uppercaseCodeLength(text)
        let isCodeWithKana = codeLength > 0 && isRomaji
            && text.dropFirst(codeLength).prefix(while: \.isLower).contains(where: \.isVowel)
        return (text.first.isUpper && !isCodeWithKana) || (isRomaji && startsWithProductName(text))
    }

    /// 「iPhone」「iOS」「eBay」のように、小文字の i か e に大文字の子音が続く名前で始まるか
    private func startsWithProductName(_ text: RomajiText) -> Bool {
        guard text.first.isOne(of: "ie") else { return false }
        let rest = text.dropFirst()
        return (rest.first.isUpper && !rest.first.isOne(of: "AIUEO")) || rest.has("OS")
    }

    /// かなにせず、打ったとおりに残す範囲。数字に付いた記号、単位、指数の「e」など
    func literals(_ text: RomajiText, commaPeriod: Bool) -> [Range<Int>] {
        let formulas = isRomaji ? NumericInput.formulas(text, isKana: startsWithKana) : []
        // かな入力では、数字もかなのキー
        let hasNumber = text.contains { $0.isDigit && mapping[String(UnicodeScalar($0))] == nil }
        var ranges: [Range<Int>] = []
        var start = text.startIndex
        while start < text.endIndex {
            let isInFormula = formulas.contains { $0.contains(start) }
            let length = isInFormula || hasNumber
                ? literalLength(text[..<start], text[start...], isInFormula: isInFormula, commaPeriod: commaPeriod)
                : 0
            if length > 0 { ranges.append(start..<(start + length)) }
            start += max(length, 1)
        }
        return ranges
    }

    private func startsWithKana(_ text: RomajiText) -> Bool {
        kanaKeyLengths.contains { length in
            text.count >= length && kanaKeys.contains(text.prefix(length).string)
        }
    }

    /// `head` のあとの `rest` の先頭のうち、打ったとおりに残す長さ
    private func literalLength(
        _ head: RomajiText, _ rest: RomajiText, isInFormula: Bool, commaPeriod: Bool
    ) -> Int {
        guard let first = rest.first else { return 0 }
        if first.isAlphabetic {
            guard isRomaji else { return 0 }
            let isLiteral = isInFormula
                || (first.isUpper && NumericInput.uppercaseCodeLength(rest) > 0)
                || (first.isLower && NumericInput.isVariable(head, first, rest.dropFirst()))
            return isLiteral ? 1 : literalLetterCount(head, rest)
        }
        let isBetweenDigits = head.last.isDigit && rest.dropFirst().first.isDigit
        let isLiteral: Bool
        switch UnicodeScalar(first) {
        case "-" where isSymbol("-", "ー"):
            isLiteral = isInFormula || isMinus(head, rest)
        case "/" where isSymbol("/", "・"):
            isLiteral = isInFormula || isBetweenDigits || isAfterVariable(head, rest)
        case "." where isSymbol(".", "。") && !commaPeriod:
            isLiteral = isDecimalPoint(head, rest, isInFormula: isInFormula)
        case "," where isSymbol(",", "、") && !commaPeriod, ":" where isSymbol(":", "ー"):
            // AZIK では「:」で長音を入れる
            isLiteral = isBetweenDigits
        default:
            isLiteral = false
        }
        return isLiteral ? 1 : 0
    }

    /// 「x-1」「x/2」の「x」のあとか
    private func isAfterVariable(_ head: RomajiText, _ rest: RomajiText) -> Bool {
        guard isRomaji, let last = head.last, last.isLower else { return false }
        return NumericInput.isVariable(head.dropLast(), last, rest)
    }

    private func isMinus(_ head: RomajiText, _ rest: RomajiText) -> Bool {
        let tail = rest.dropFirst()
        // 「1-」のように、続きがまだないときも、打ったとおりにする
        return (head.last.isDigit && (tail.first.isDigit || tail.isEmpty))
            || (NumericInput.canPrecedeMinus(head) && tail.droppingFirst(of: ".").first.isDigit)
            || NumericInput.isMinusAfterGa(head, tail)
            || isAfterVariable(head, rest)
    }

    private func isDecimalPoint(_ head: RomajiText, _ rest: RomajiText, isInFormula: Bool) -> Bool {
        let tail = rest.dropFirst()
        // 「1.準備」のような、先頭の番号
        if !head.isEmpty && head.allSatisfy(\.isDigit) && tail.first.isAlphabetic { return true }
        guard tail.first.isDigit else { return false }
        let beforeSign = head.droppingLast(of: "+-")
        // 「x=1/.5」は式に含まれる
        return isInFormula || head.last.isDigit || NumericInput.canPrecedeMinus(beforeSign)
            // 「気温が-.5度」
            || (head.last.isOne(of: "-") && NumericInput.isMinusAfterGa(beforeSign, rest))
    }

    /// 数字に続く `rest` のうち、英字のまま残す長さ
    private func literalLetterCount(_ head: RomajiText, _ rest: RomajiText) -> Int {
        let isPercent = head.dropping(suffix: "%")?.last.isDigit ?? false
        if isPercent && rest.prefix(3).string.lowercased() == "off" {
            // 「10%offu」は「オッフ」を打っている途中かもしれない
            return rest.dropFirst(3).has("u") ? 0 : 3
        }
        guard isPercent || head.last.isDigit else { return 0 }
        // 「6.02e23」「1e+10」
        if rest.first.isOne(of: "eE") && mapping["e"] == "え" {
            let digits = rest.dropFirst().droppingFirst(of: "+-")
            if digits.first.isDigit { return rest.count - digits.count }
        }
        // 「1st」「2nd」。「2ndesu」(2 んです) のように、続きがあるときは英字にしない
        // AZIK の「nd」は「ねん」
        let suffix = ordinalSuffix(head)
        if let next = rest.dropping(prefix: suffix), !next.first.isAlphabetic, mapping[suffix] == nil {
            return suffix.utf8.count
        }
        return unitLength(head, rest)
    }

    private func ordinalSuffix(_ head: RomajiText) -> String {
        let isTeen = head.dropLast().last.isOne(of: "1")
        switch head.last.map({ UnicodeScalar($0) }) {
        case "1" where !isTeen: return "st"
        case "2" where !isTeen: return "nd"
        case "3" where !isTeen: return "rd"
        default: return "th"
        }
    }

    private func unitLength(_ head: RomajiText, _ rest: RomajiText) -> Int {
        // 「64bit」。「64bitto」は「64 ビット」
        if let next = rest.dropping(prefix: "bit"), !next.has("t"), mapping["bt"] == nil,
           NumericInput.canFollowUnit(next) {
            return 3
        }
        let unit = simpleUnitLength(rest)
        if let length = ratioUnitLength(rest, unit: unit) { return length }
        // 「500gijou」(500g 以上)。「gi」を「ぎ」にしない。「dai1gijou」は「第1議場」
        if unit == 0, !head.trimmingSuffix(while: \.isDigit).ends(with: "dai") {
            let ambiguousUnit = NumericInput.ambiguousUnits.first {
                rest.dropping(prefix: $0).map(NumericInput.startsWithWordJoinedToUnit) ?? false
            }
            return ambiguousUnit?.utf8.count ?? 0
        }
        return unit
    }

    /// 「10km/h」「5m/s」の長さ
    private func ratioUnitLength(_ rest: RomajiText, unit: Int) -> Int? {
        guard isSymbol("/", "・") else { return nil }
        var numerator = unit
        if unit == 0 { numerator = rest.has("mm/") ? 2 : rest.first.isOne(of: "gml") ? 1 : 0 }
        guard numerator > 0, let per = rest.dropFirst(numerator).dropping(prefix: "/") else { return nil }
        return NumericInput.perUnits
            .filter { per.dropping(prefix: $0).map(NumericInput.canFollowUnit) ?? false }
            .map { numerator + 1 + $0.utf8.count }.max()
    }

    /// 「kg」「mA」のような単位や、「3D」「2FA」のように大文字で打った部分の長さ
    private func simpleUnitLength(_ rest: RomajiText) -> Int {
        // 「3mgurai」は「3m」「ぐらい」で、「3mg」ではない
        if rest.dropFirst().hasAny(["gurai", "goto"]) { return 0 }
        // 「1mgatarinai」は「1m」「が足りない」。「1mgaru」「1mgatari」は「1mg」のまま
        if let next = rest.dropping(prefix: "mga"), !NumericInput.startsWithVerbWithoutA(next),
           !NumericInput.startsWithWordJoinedToUnit(rest.dropFirst(2)) {
            return 0
        }
        let unit = NumericInput.units.filter { unit in
            guard let next = rest.dropping(prefix: unit) else { return false }
            // AZIK の「km」は「かも」
            let isKana = !unit.utf8.contains(where: \.isUpper) && hasKey(startingWith: String(unit.prefix(2)))
            return !isKana && (!unit.hasSuffix("a") || NumericInput.canFollowUnit(next))
        }.map(\.utf8.count).max()
        return unit ?? rest.count(while: \.isUpper)
    }

    /// `key` が、標準の表のとおりの記号に割り当てられているかどうか。かな入力では、かなのキー
    private func isSymbol(_ key: String, _ kana: String) -> Bool {
        mapping[key] == kana
    }
}
