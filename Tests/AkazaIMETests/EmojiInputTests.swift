import Cocoa
import InputMethodKit
import XCTest

@testable import AkazaIME

/// 「:eyes」で出した絵文字を選んだときの表示と確定を確かめる。
final class EmojiInputTests: XCTestCase {
    private let client = MockTextInput()

    override func setUp() {
        ServerReadiness.shared.markNotReady()
    }

    override func tearDown() {
        AkazaInputController.candidateWindow.hide()
    }

    func testDecodesEmoji() throws {
        let json = """
        [{"segments": [], "cost": 0, "emoji": {"shortcode": "eyes", "closed": true}}, {"segments": [], "cost": 2}]
        """
        let paths = try JSONDecoder().decode([KBestPath].self, from: Data(json.utf8))
        XCTAssertEqual(paths.map(\.emoji), [EmojiShortcode(shortcode: "eyes", closed: true), nil])
    }

    func testSuggestionShowsShortcode() {
        XCTAssertEqual(makeSession(exact: false).displayTexts, [":え", "👀 :eyes:", "👁️ :eye:"])
    }

    func testEnterWithoutChoosingCommitsTypedText() throws {
        for exact in [true, false] {
            let client = MockTextInput()
            let controller = try makeController(makeSession(exact: exact))
            press("\r", 36, controller, client)
            XCTAssertEqual(client.insertedTexts, [":え"])
        }
    }

    func testTabChoosesEmoji() throws {
        let controller = try makeController(makeSession(exact: false))
        press("\t", 48, controller)
        XCTAssertEqual(client.markedText, "👀")
        press("\r", 36, controller)
        XCTAssertEqual(client.insertedTexts, ["👀"])
        XCTAssertFalse(controller.hasPreedit)
        XCTAssertTrue(controller.leftContext.words.isEmpty)
    }

    func testBackspaceAndEscapeCancelChoice() throws {
        for (characters, keyCode) in [("\u{7F}", UInt16(51)), ("\u{1B}", UInt16(53))] {
            let controller = try makeController(makeSession(exact: false))
            press("\t", 48, controller)
            press(characters, keyCode, controller)
            XCTAssertEqual(client.markedText, ":え")
            press("\r", 36, controller)
            XCTAssertEqual(client.insertedTexts.last, ":え")
        }
    }

    func testTypingAfterChoosingCommitsEmoji() throws {
        let controller = try makeController(makeSession(exact: false))
        press("\t", 48, controller)
        press("x", 7, controller)
        XCTAssertEqual(client.insertedTexts, ["👀"])
        XCTAssertEqual(controller.rawRomajiInput, "x")
    }

    func testKeysWithoutTextKeepChosenEmoji() throws {
        // fn+delete、Home、PageDown、F1
        for (characters, keyCode) in [("\u{F728}", UInt16(117)), ("\u{F729}", 115), ("\u{F72D}", 121), ("\u{F704}", 122)] {
            let controller = try makeController(makeSession(exact: false))
            press("\t", 48, controller)
            press(characters, keyCode, controller)
            XCTAssertEqual(client.insertedTexts, [])
            guard case .suggesting(let session) = controller.inputState else { return XCTFail("絵文字を選んでいない") }
            XCTAssertEqual(session.chosenEmoji?.shortcode, "eyes")
        }
    }

    /// 先頭の絵文字は、最初の Tab か ↓ で選ぶ。もう一度押すと次に進む。
    func testFirstMoveChoosesLeadingEmoji() throws {
        for (characters, keyCode) in [("\t", UInt16(48)), ("\u{F701}", 125)] {
            let controller = try makeController(makeSession(exact: true))
            press(characters, keyCode, controller)
            XCTAssertEqual(client.markedText, "👀")
            press(characters, keyCode, controller)
            XCTAssertEqual(client.markedText, "👁️")
        }
    }

    func testSpaceConvertsExactShortcode() throws {
        let controller = try makeController(makeSession(exact: true))
        press(" ", 49, controller)
        XCTAssertEqual(client.markedText, "👀")
        // ほかの絵文字も選べる
        press(" ", 49, controller)
        XCTAssertEqual(client.markedText, "👁️")
    }

    func testClosedShortcodeIsChosen() throws {
        let controller = try makeController(makeSession(exact: true, closed: true))
        press("\r", 36, controller)
        XCTAssertEqual(client.insertedTexts, ["👀"])
    }

    /// 絵文字の読みはひらがなではないので、学習や、文節の長さの変更には使わない。
    func testEmojiIsNotLearnedOrResized() {
        let ryoukai = candidate("了解", "りょうかい")
        let path = KBestPath(
            segments: [[ryoukai], [candidate("👀", ":eyes")]], cost: 0,
            emoji: EmojiShortcode(shortcode: "eyes", closed: false)
        )
        let session = ConversionSession(typedHiragana: "りょうかい:えいぇ", path: path)
        XCTAssertEqual(session.committedText, "了解👀")
        XCTAssertEqual(session.learnableCandidates.map(\.surface), ["了解"])
        XCTAssertNil(session.forceRangesForExtendRight())
        XCTAssertNil(session.forceRangesForExtendLeft())
    }

    func testReconvertedSessionKeepsEmoji() throws {
        let session = makeSession(exact: true).toConversionSession()
        let result = try XCTUnwrap(session.reconverted(with: makeSession(exact: false).paths, resetClauseIndex: 0))
        XCTAssertEqual(result.committedText, "👀")
        XCTAssertTrue(result.hasEmoji)
    }

    func testSendsRomajiOnlyWithColon() throws {
        let controller = try XCTUnwrap(AkazaInputController(server: nil, delegate: nil, client: nil))
        press("a", 0, controller)
        XCTAssertNil(controller.emojiRomaji)
        press("\r", 36, controller)
        press(":", 39, controller)
        XCTAssertEqual(controller.emojiRomaji, ":")
    }

    private func makeSession(exact: Bool, closed: Bool = false) -> SuggestSession {
        let eyes = candidate("👀", ":ey")
        let eye = candidate("👁️", ":ey")
        let emojis = [
            KBestPath(segments: [[eyes, eye]], cost: 0, emoji: EmojiShortcode(shortcode: "eyes", closed: closed)),
            KBestPath(segments: [[eye, eyes]], cost: 0, emoji: EmojiShortcode(shortcode: "eye", closed: closed))
        ]
        let typed = [KBestPath(segments: [[candidate(":え", ":え")]], cost: 0)]
        return SuggestSession(originalHiragana: ":え", paths: exact ? emojis + typed : typed + emojis)
    }

    private func candidate(_ surface: String, _ yomi: String) -> ConvertCandidate {
        ConvertCandidate(surface: surface, yomi: yomi, cost: 0)
    }

    private func makeController(_ session: SuggestSession) throws -> AkazaInputController {
        let controller = try XCTUnwrap(AkazaInputController(server: nil, delegate: nil, client: nil))
        controller.composedHiragana = session.originalHiragana
        controller.inputState = .suggesting(session)
        return controller
    }

    private func press(
        _ characters: String, _ keyCode: UInt16, _ controller: AkazaInputController, _ client: MockTextInput? = nil
    ) {
        guard let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
        ) else {
            fatalError("failed to create NSEvent")
        }
        XCTAssertTrue(controller.handle(event, client: client ?? self.client))
    }
}

private final class MockTextInput: NSObject, IMKTextInput {
    var insertedTexts: [String] = []
    var markedText = ""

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

    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        markedText = (string as? NSAttributedString)?.string ?? ""
    }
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
