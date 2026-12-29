import Cocoa
import InputMethodKit
import XCTest

@testable import AkazaIME

/// サジェスト中に、かなになる前のローマ字が残っていても消えないことを確かめる。
final class SuggestingPendingRomajiTests: XCTestCase {
    override func setUp() {
        ServerReadiness.shared.markNotReady()
    }

    override func tearDown() {
        AkazaInputController.candidateWindow.hide()
    }

    func testEnterCommitsPendingRomaji() throws {
        let client = MockTextInput()
        let controller = try makeSuggestingController(pendingRomaji: "j")
        press("\r", 36, controller, client)
        XCTAssertEqual(client.insertedTexts, ["かんj"])
    }

    func testSpaceConvertsWithPendingRomaji() throws {
        let controller = try makeSuggestingController(pendingRomaji: "j")
        press(" ", 49, controller, MockTextInput())
        XCTAssertEqual(controller.composedHiragana, "かんj")
        XCTAssertNotNil(controller.actionWhenServerReady)
    }

    func testSpaceUsesSuggestionWithoutPendingRomaji() throws {
        let controller = try makeSuggestingController(pendingRomaji: "")
        press(" ", 49, controller, MockTextInput())
        guard case .converting(let session) = controller.inputState else { return XCTFail("変換中になっていない") }
        XCTAssertEqual(session.committedText, "缶")
    }

    private func makeSuggestingController(pendingRomaji: String) throws -> AkazaInputController {
        let controller = try XCTUnwrap(AkazaInputController(server: nil, delegate: nil, client: nil))
        let path = KBestPath(segments: [[ConvertCandidate(surface: "缶", yomi: "かん", cost: 0)]], cost: 0)
        controller.composedHiragana = "かん"
        controller.romajiConverter.setBuffer(pendingRomaji)
        controller.inputState = .suggesting(SuggestSession(originalHiragana: "かん", paths: [path]))
        return controller
    }

    private func press(
        _ characters: String, _ keyCode: UInt16, _ controller: AkazaInputController, _ client: MockTextInput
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
