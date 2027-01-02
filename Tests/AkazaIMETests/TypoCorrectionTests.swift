import Cocoa
import InputMethodKit
import XCTest

@testable import AkazaIME

/// 打ち間違いを直した変換結果の表示と、取り消したときの動作を確かめる。
final class TypoCorrectionTests: XCTestCase {
    private let typed = "おねぎあします"
    private let corrected = "おねがいします"

    override func tearDown() {
        AkazaInputController.candidateWindow.hide()
    }

    func testDecodesCorrection() throws {
        let json = """
        [{"segments": [], "cost": 1, "correction": {"romaji": "ka", "yomi": "か"}}, {"segments": [], "cost": 2}]
        """
        let paths = try JSONDecoder().decode([KBestPath].self, from: Data(json.utf8))
        XCTAssertEqual(paths.map(\.correction), [TypoCorrection(romaji: "ka", yomi: "か"), nil])
    }

    func testSuggestionShowsTypedAndCorrectedYomi() {
        XCTAssertEqual(makeSuggestSession().displayTexts, [
            "お願いします（補正: おねぎあします → おねがいします）", "お葱あします"
        ])
    }

    func testSpaceConvertsCorrectedYomi() throws {
        let controller = try makeController()
        controller.inputState = .suggesting(makeSuggestSession())
        press(" ", 49, controller)

        let session = try XCTUnwrap(convertingSession(controller))
        XCTAssertEqual(session.committedText, "お願いします")
        XCTAssertEqual(session.originalHiragana, corrected)
    }

    func testSelectingTypedResultConvertsAsTyped() throws {
        let controller = try makeController()
        controller.inputState = .suggesting(makeSuggestSession())
        press("\t", 48, controller)
        press(" ", 49, controller)

        let session = try XCTUnwrap(convertingSession(controller))
        XCTAssertEqual(session.committedText, "お葱あします")
        XCTAssertEqual(session.originalHiragana, typed)
        XCTAssertNil(session.correction)
    }

    func testEscapeAndBackspaceRestoreTypedInput() throws {
        for (characters, keyCode) in [("\u{1B}", UInt16(53)), ("\u{7F}", UInt16(51))] {
            let controller = try makeController()
            controller.inputState = .suggesting(makeSuggestSession())
            press(" ", 49, controller)
            press(characters, keyCode, controller)

            XCTAssertNil(convertingSession(controller))
            XCTAssertEqual(controller.composedHiragana, typed)
            XCTAssertEqual(controller.uncorrectedYomi, typed)
        }
    }

    func testEnterInSuggestingCommitsTypedHiragana() throws {
        let client = MockTextInput()
        let controller = try makeController()
        controller.inputState = .suggesting(makeSuggestSession())
        press("\r", 36, controller, client: client)
        XCTAssertEqual(client.insertedTexts, [typed])
    }

    func testReconvertedSessionKeepsCorrection() throws {
        let session = makeSuggestSession().toConversionSession()
        let result = try XCTUnwrap(session.reconverted(with: [KBestPath(segments: session.clauses, cost: 0)], resetClauseIndex: 0))
        XCTAssertEqual(result.correction, AppliedCorrection(typedHiragana: typed, romaji: "onegaishimasu"))
    }

    func testRawRomajiStartsOverWithNewInput() throws {
        let controller = try makeController()
        controller.rawRomajiInput = "Java"
        press("か", 0, controller)
        XCTAssertEqual(controller.rawRomajiInput, "か")
    }

    private func makeSuggestSession() -> SuggestSession {
        SuggestSession(originalHiragana: typed, paths: [
            KBestPath(
                segments: [[ConvertCandidate(surface: "お願いします", yomi: corrected, cost: 0)]], cost: 0,
                correction: TypoCorrection(romaji: "onegaishimasu", yomi: corrected)
            ),
            KBestPath(segments: [[ConvertCandidate(surface: "お葱あします", yomi: typed, cost: 0)]], cost: 0)
        ])
    }

    private func convertingSession(_ controller: AkazaInputController) -> ConversionSession? {
        guard case .converting(let session) = controller.inputState else { return nil }
        return session
    }

    private func makeController() throws -> AkazaInputController {
        try XCTUnwrap(AkazaInputController(server: nil, delegate: nil, client: nil))
    }

    private func press(
        _ characters: String, _ keyCode: UInt16, _ controller: AkazaInputController,
        client: MockTextInput = MockTextInput()
    ) {
        guard let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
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
