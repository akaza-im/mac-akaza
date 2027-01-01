import Cocoa
import InputMethodKit
import XCTest

@testable import AkazaIME

/// 数字に付けて打った記号や単位が、かなにならないことを確かめる。
final class NumericInputTests: XCTestCase {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    private let originalTableDirectory = RomajiConverter.tableDirectory

    override func setUp() {
        RomajiConverter.tableDirectory = Self.root.appendingPathComponent("resources/romkan").path
        ServerReadiness.shared.markNotReady()
    }

    override func tearDown() {
        RomajiConverter.tableDirectory = originalTableDirectory
        AkazaInputController.candidateWindow.hide()
    }

    /// akaza-server のテストでも同じファイルを使い、libakaza と同じ読みになることを確かめている。
    func testSameYomiAsLibakaza() throws {
        let path = Self.root.appendingPathComponent("Tests/data/romaji-yomi.tsv")
        let lines = try String(contentsOf: path, encoding: .utf8).split(separator: "\n").filter { !$0.hasPrefix("# ") }
        XCTAssertGreaterThan(lines.count, 1000)
        var converters: [String: RomajiConverter] = [:]
        for line in lines {
            let fields = line.split(separator: "\t").map(String.init)
            let converter = converters[fields[0]] ?? RomajiConverter(tableName: fields[0])
            converters[fields[0]] = converter
            XCTAssertEqual(type(fields[2], converter, commaPeriod: fields[1] == "，．"), fields[3], String(line))
        }
    }

    /// 1 文字ずつ打ったときの読み
    private func type(_ romaji: String, _ converter: RomajiConverter, commaPeriod: Bool) -> String {
        var input = ComposingInput()
        var typed = ""
        var kana = ""
        for char in romaji {
            typed.append(char)
            kana = input.update(
                romaji: typed, isKeypad: false, converter: converter, commaPeriod: commaPeriod
            ).kana
        }
        return kana + (converter.flush() ?? "")
    }

    /// 濁点などが続くかもしれないキーで終わっても、かなにする
    func testFlushConvertsKeyWaitingForNextKey() {
        for (table, typed, expected) in [
            ("kana", "a", "ち"), ("kana", "4", "う"), ("kana", "ekt", "いのか"), ("kana", "4@", "ゔ"),
            ("default", "kan", "かん"), ("default", "kak", "かk"), ("azik", "kan", "かん")
        ] {
            let converter = RomajiConverter(tableName: table)
            XCTAssertEqual(type(typed, converter, commaPeriod: false), expected, "\(table) \(typed)")
        }
    }

    func testPreeditFollowsLaterInput() throws {
        let controller = try makeController()
        var preedits: [String] = []
        for char in "3.14" {
            type(String(char), controller)
            preedits.append(preedit(controller))
        }
        XCTAssertEqual(preedits, ["3", "3。", "3.1", "3.14"])
    }

    func testUppercaseLetters() throws {
        // 数字に付いた大文字のあとは、かなにする。ほかの大文字のあとは、英字のまま入力する
        for (typed, expected, isDirect) in [
            ("10kWno", "10kWの", false), ("A4saizu", "A4さいず", false), ("5GBijou", "5GBいじょう", false),
            ("Java", "Java", true), ("haIMEwo", "はIMEwo", true), ("iPhone", "iPhone", true), ("K8s", "K8s", true)
        ] {
            let controller = try makeController()
            type(typed, controller)
            XCTAssertEqual(preedit(controller), expected)
            XCTAssertEqual(controller.isDirectInputMode, isDirect, typed)
        }
    }

    func testKeypadSymbolsAreNotConverted() throws {
        let controller = try makeController()
        type("3.", controller, flags: .numericPad)
        XCTAssertEqual(preedit(controller), "3.")
        type("ka/", controller)
        type("/", controller, flags: .numericPad)
        XCTAssertEqual(preedit(controller), "3.か・/")
    }

    func testBackspaceErasesUnitsOneByOne() throws {
        let controller = try makeController()
        type("ge10kg", controller)
        var preedits: [String] = []
        for _ in 0..<5 {
            press("\u{7F}", 51, controller)
            preedits.append(preedit(controller))
        }
        XCTAssertEqual(preedits, ["げ10k", "げ10", "げ1", "げ", ""])
    }

    /// 変換をやめて文字を消したあとは、消した数字に続くものとして読まない
    func testBackspaceAfterCancelingConversionErasesRomaji() throws {
        let controller = try makeController()
        type("su-pa-3", controller)
        press(" ", 49, controller)
        press("\u{7F}", 51, controller)
        XCTAssertEqual(controller.rawRomajiInput, "su-pa-")
        type("-", controller)
        XCTAssertEqual(preedit(controller), "すーぱーー")
    }

    /// 読みの残りが打ち直したときと変わっても、消した文字はローマ字に残さない
    func testBackspaceAfterCancelingConversionErasesLiterals() throws {
        for (typed, rest, preeditAfterErase, next, yomi) in [
            ("3.1", "3.", "3。", "2", "3.2"), ("12/3", "12/", "12・", "4", "12/4"), ("10kg", "10k", "10k", "m", "10km")
        ] {
            let controller = try makeController()
            type(typed, controller)
            press(" ", 49, controller)
            press("\u{7F}", 51, controller)
            XCTAssertEqual(controller.rawRomajiInput, rest)
            XCTAssertEqual(preedit(controller), preeditAfterErase)
            type(next, controller)
            XCTAssertEqual(preedit(controller), yomi)
            press("\u{F70D}", 109, controller) // F10
            XCTAssertEqual(controller.functionKeyState?.displayText, rest + next)
        }
    }

    /// 1 文字分だけを消し、消した文字をローマ字に残さない。入力中でも、変換をやめたあとでも同じ
    func testBackspaceErasesRomajiOfLastCharacter() throws {
        for (table, typed, rests) in [
            ("default", "10kg", ["10k", "10", "1"]), ("default", "10km/h", ["10km/", "10km", "10k", "10"]),
            ("default", "kyou3nin", ["kyou3ni", "kyou3", "kyou", "kyo", ""]), ("default", "kan3", ["kan", "ka", ""]),
            ("default", "kanya", ["ka"]), ("default", "kannya", ["kann", "ka"]), ("default", "3.1", ["3.", "3", ""]),
            ("kana", "te", ["t", ""]), ("kana", "t@e", ["t@", ""]), ("kana", "4e", ["4", ""])
        ] {
            for cancelsConversion in [false, true] {
                let controller = try makeController(table: table)
                type(typed, controller)
                if cancelsConversion { press(" ", 49, controller) }
                for rest in rests {
                    press("\u{7F}", 51, controller)
                    XCTAssertEqual(controller.rawRomajiInput, rest, "\(table) \(typed)")
                    // 残りを初めから打ったときと同じ
                    let expected = try makeController(table: table)
                    type(rest, expected)
                    XCTAssertEqual(preedit(controller), preedit(expected), "\(table) \(typed) \(rest)")
                }
                guard let last = rests.last, !last.isEmpty else { continue }
                press("\u{F70D}", 109, controller) // F10
                XCTAssertEqual(controller.functionKeyState?.displayText, last)
            }
        }
    }

    func testEnterAfterBackspaceCommitsRemainingKana() throws {
        for (table, typed, expected) in [("default", "kan3", "かん"), ("kana", "te", "か")] {
            let client = MockTextInput()
            let controller = try makeController(table: table)
            type(typed, controller)
            press("\u{7F}", 51, controller, client: client)
            press("\r", 36, controller, client: client)
            XCTAssertEqual(client.insertedTexts, [expected])
        }
    }

    /// 変換をやめて「ん」に決まった「n」は、続けて母音を打っても「な」にしない
    func testFixedKanaIsKeptAfterCancelingConversion() throws {
        let controller = try makeController()
        type("kan", controller)
        press(" ", 49, controller)
        type("a3.5", controller)
        XCTAssertEqual(preedit(controller), "かんあ3.5")
    }

    /// 変換をやめることを繰り返しても、決まった「ん」より前まで、読みとローマ字をそろえて消す
    func testBackspaceAfterCancelingConversionRepeatedly() throws {
        let controller = try makeController()
        for typed in ["kin", "a", "n", "a"] {
            type(typed, controller)
            press(" ", 49, controller)
        }
        XCTAssertEqual(preedit(controller), "きんあんあ")
        for (romaji, kana) in [("kinan", "きんあん"), ("kina", "きんあ"), ("kin", "きん"), ("ki", "き")] {
            press("\u{7F}", 51, controller)
            XCTAssertEqual(controller.rawRomajiInput, romaji)
            XCTAssertEqual(controller.composedHiragana + (controller.romajiConverter.pendingRomaji == "n" ? "ん" : ""), kana)
        }
    }

    /// 変換結果が届いてから Esc で取り消すことを繰り返しても、F10 の結果が残りの読みと合う
    func testFunctionKeyAfterEscapingConversionRepeatedly() throws {
        let controller = try makeController()
        for (typed, kana) in [("kan", "かん"), ("an", "かんあん")] {
            type(typed, controller)
            press(" ", 49, controller)
            XCTAssertEqual(controller.composedHiragana, kana)
            // startConversion に結果が届いたときと同じ状態にする
            let path = KBestPath(segments: [[ConvertCandidate(surface: kana, yomi: kana, cost: 0)]], cost: 0)
            controller.inputState = .converting(ConversionSession(typedHiragana: kana, path: path))
            controller.composedHiragana = ""
            press("\u{1B}", 53, controller)
            XCTAssertEqual(preedit(controller), kana)
        }
        type("3", controller)
        for _ in 0..<3 { press("\u{7F}", 51, controller) }
        XCTAssertEqual(controller.rawRomajiInput, "kan")
        press("\u{F70D}", 109, controller) // F10
        XCTAssertEqual(controller.functionKeyState?.displayText, "kan")
    }

    func testDigitRightAfterConversionIsInput() throws {
        // Home (115) のように何もしないキーを挟んでも同じ
        for ignoredKeyCodes in [[], [UInt16(115)]] {
            let client = MockTextInput()
            let controller = try makeConvertingController()
            for keyCode in ignoredKeyCodes { press("\u{F729}", keyCode, controller, client: client) }
            press("3", 20, controller, client: client)
            XCTAssertEqual(client.insertedTexts, ["会議は"])
            XCTAssertEqual(preedit(controller), "3")
        }
    }

    func testDigitAfterNavigationSelectsCandidate() throws {
        for (characters, keyCode) in [(" ", UInt16(49)), ("\u{F701}", 125), ("\u{F703}", 124)] {
            let client = MockTextInput()
            let controller = try makeConvertingController()
            press(characters, keyCode, controller, client: client)
            press("3", 20, controller, client: client)
            XCTAssertEqual(client.insertedTexts, ["懐疑は"])
            XCTAssertEqual(preedit(controller), "")
        }
    }

    func testZeroRightAfterConversionOpensAlternatives() throws {
        let controller = try makeConvertingController()
        press("0", 29, controller)
        XCTAssertNotNil(controller.alternativeSelectionState)
    }

    private func preedit(_ controller: AkazaInputController) -> String {
        controller.composedHiragana + controller.romajiConverter.pendingRomaji
    }

    private func makeController(table: String = "default") throws -> AkazaInputController {
        let controller = try XCTUnwrap(AkazaInputController(server: nil, delegate: nil, client: nil))
        controller.romajiConverter.reload(tableName: table)
        return controller
    }

    private func makeConvertingController() throws -> AkazaInputController {
        let controller = try makeController()
        let candidates = ["会議は", "開議は", "懐疑は"].map { ConvertCandidate(surface: $0, yomi: "かいぎは", cost: 0) }
        let path = KBestPath(segments: [candidates], cost: 0)
        controller.inputState = .suggesting(SuggestSession(originalHiragana: "かいぎは", paths: [path]))
        press(" ", 49, controller)
        return controller
    }

    private func type(
        _ text: String, _ controller: AkazaInputController, flags: NSEvent.ModifierFlags = []
    ) {
        for char in text { press(String(char), 0, controller, flags: flags) }
    }

    private func press(
        _ characters: String, _ keyCode: UInt16, _ controller: AkazaInputController,
        client: MockTextInput = MockTextInput(), flags: NSEvent.ModifierFlags = []
    ) {
        guard let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
        ) else {
            fatalError("failed to create NSEvent")
        }
        XCTAssertTrue(controller.handle(event, client: client))
    }
}

private final class MockTextInput: NSObject, IMKTextInput {
    var insertedTexts: [String] = []

    func insertText(_ string: Any!, replacementRange: NSRange) {
        if let attributed = string as? NSAttributedString {
            insertedTexts.append(attributed.string)
            return
        }
        if let text = string as? String {
            insertedTexts.append(text)
            return
        }
        insertedTexts.append(String(describing: string))
    }

    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {}
    func selectedRange() -> NSRange { NSRange(location: 0, length: 0) }
    func markedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! { nil }
    func length() -> Int { 0 }
    func characterIndex(
        for point: NSPoint,
        tracking mappingMode: IMKLocationToOffsetMappingMode,
        inMarkedRange: UnsafeMutablePointer<ObjCBool>!
    ) -> Int { 0 }
    func attributes(
        forCharacterIndex index: Int,
        lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!
    ) -> [AnyHashable: Any]! { [:] }
    func validAttributesForMarkedText() -> [Any]! { [] }
    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
    func selectMode(_ modeIdentifier: String!) {}
    func supportsUnicode() -> Bool { true }
    func bundleIdentifier() -> String! { "test.client" }
    func windowLevel() -> CGWindowLevel { 0 }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { "test-client" }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect { .zero }
}
