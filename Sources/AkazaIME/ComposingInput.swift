import Foundation

/// 打ったローマ字の、どこからどこまでをかなにするか。
///
/// 「3.」は「3。」だが「3.14」は「3.14」のまま、というように、あとから打った文字で前の読みも変わるので、
/// 1 文字打つごとに全体をかなにし直す。
struct ComposingInput: Equatable {
    /// これより前のローマ字は、かなにし直さない。変換をやめて「ん」に決まった「n」などを変えないため
    private(set) var start = 0
    /// `start` より前の読み
    private(set) var prefix = ""
    /// `start` の時点で直接入力モードだったか
    private(set) var startsDirectly = false
    /// テンキーで打った文字の位置。「/」や「.」を、「・」や「。」にせずそのまま入力する
    private(set) var keypadPositions: Set<Int> = []

    /// 最後にかなにした結果。ほかの処理で読みが変わったことを見つけるために使う
    private var kana = ""
    private var pendingRomaji = ""

    struct Result: Equatable {
        /// かなになった部分。まだかなになっていないローマ字は `RomajiConverter.pendingRomaji` にある
        let kana: String
        /// 英字のまま入力し、変換しないで確定するか
        let isDirect: Bool
    }

    /// 今の読みが最後にかなにした結果と違えば、今の読みは変えずに、続きだけをかなにするようにする。
    mutating func sync(romajiCount: Int, kana: String, pendingRomaji: String, isDirect: Bool) {
        guard self.kana != kana || self.pendingRomaji != pendingRomaji else { return }
        self = ComposingInput()
        start = max(romajiCount - pendingRomaji.count, 0)
        prefix = kana
        startsDirectly = isDirect
        self.kana = kana
        self.pendingRomaji = pendingRomaji
    }

    /// 打った文字を加えた `romaji` の全体をかなにする。
    mutating func update(
        romaji: String, isKeypad: Bool, converter: RomajiConverter, commaPeriod: Bool
    ) -> Result {
        keypadPositions = keypadPositions.filter { $0 < romaji.count - 1 }
        if isKeypad { keypadPositions.insert(romaji.count - 1) }
        let result = converter.compose(romaji, input: self, commaPeriod: commaPeriod)
        kana = prefix + result.kana
        pendingRomaji = converter.pendingRomaji
        return Result(kana: kana, isDirect: result.isDirect)
    }

    /// 入力の履歴がないときに、`romaji` と読みの末尾の 1 文字分を消す。まだかなになっていないローマ字は
    /// `RomajiConverter.pendingRomaji` に残る。
    ///
    /// 「げ」(ge) や「きょ」(kyo) はまとめて消し、「10kg」のように打ったとおりに入ったところは 1 文字ずつ消す。
    /// 「3.1」から「1」を消すと「3。」になるように、残りの読みも決め直す。
    mutating func eraseLast(
        romaji: String, kana: String, converter: RomajiConverter, commaPeriod: Bool
    ) -> (romaji: String, kana: String) {
        let shown = kana + converter.pendingRomaji
        // 前から続けてかなにしたものと合わなければ、全体をかなにし直したものと比べる
        var whole = ComposingInput()
        whole.keypadPositions = keypadPositions
        for input in [self, whole] where input.start < romaji.count {
            let result = converter.compose(romaji, input: input, commaPeriod: commaPeriod)
            let pending = converter.pendingRomaji
            let isSame = [pending, converter.flush() ?? ""].contains { shown == input.prefix + result.kana + $0 }
            guard isSame else { continue }
            self = input
            return eraseLastUnit(romaji, isDirect: result.isDirect, converter: converter, commaPeriod: commaPeriod)
        }
        // 読みがローマ字と対応していないときは、それぞれの末尾を消す
        let rest = whole.eraseLastUnit(romaji, isDirect: false, converter: converter, commaPeriod: commaPeriod)
        converter.clear()
        return (rest.romaji, String(shown.dropLast()))
    }

    private mutating func eraseLastUnit(
        _ romaji: String, isDirect: Bool, converter: RomajiConverter, commaPeriod: Bool
    ) -> (romaji: String, kana: String) {
        guard romaji.count > start else { return (romaji, kana) }
        let isLiteral = isDirect || keypadPositions.contains(romaji.count - 1)
            || converter.endsWithLiteral(romaji, commaPeriod: commaPeriod)
        var rest = romaji
        repeat {
            rest.removeLast()
            kana = prefix + converter.compose(rest, input: self, commaPeriod: commaPeriod).kana
        } while !isLiteral && !converter.pendingRomaji.isEmpty
        pendingRomaji = converter.pendingRomaji
        return (rest, kana)
    }
}

extension RomajiConverter {
    /// `romaji` の `input.start` から後ろをかなにする。まだかなになっていない末尾は `pendingRomaji` に残す。
    fileprivate func compose(_ romaji: String, input: ComposingInput, commaPeriod: Bool) -> ComposingInput.Result {
        let text = RomajiText(romaji: romaji)
        let literals = literals(text, commaPeriod: commaPeriod)
        var isDirect = input.startsDirectly || (input.start == 0 && isLatinInput(text))
        var kana = ""
        clear()
        for (index, char) in romaji.enumerated().dropFirst(input.start) {
            // 直接入力モードは、英数字と記号のあいだだけ続く
            isDirect = isDirect && (0x21...0x7E).contains(text[index])
            let isLiteral = literals.contains { $0.contains(index) } || input.keypadPositions.contains(index)
            isDirect = isDirect || (text[index].isUpper && !isLiteral)
            if isDirect || isLiteral {
                kana += (flush() ?? "") + String(char)
            } else {
                kana += feed(char).map { self.text(of: $0, commaPeriod: commaPeriod) }.joined()
            }
        }
        return ComposingInput.Result(kana: kana, isDirect: isDirect)
    }

    private func text(of result: ConversionResult, commaPeriod: Bool) -> String {
        switch result {
        case .pending: return ""
        case .passthrough(let character): return String(character)
        case .converted(let kana):
            guard commaPeriod else { return kana }
            return kana.replacingOccurrences(of: "。", with: "．").replacingOccurrences(of: "、", with: "，")
        }
    }

    /// 最後の文字を、かなにせずに残しているか
    func endsWithLiteral(_ romaji: String, commaPeriod: Bool) -> Bool {
        literals(RomajiText(romaji: romaji), commaPeriod: commaPeriod).last?.upperBound == romaji.count
    }
}
