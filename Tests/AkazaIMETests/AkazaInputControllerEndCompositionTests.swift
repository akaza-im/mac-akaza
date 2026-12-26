import Cocoa
import InputMethodKit
import XCTest

@testable import AkazaIME

/// 入力の途中で入力ソースの切り替えなどが起きたときに、文字列が二重に入らないことを確かめる (#67)。
final class EndCompositionTests: XCTestCase {
    // commitComposition のあとに client が未確定文字列を確定し、続けて deactivateServer が呼ばれる
    func testCommitCompositionThenDeactivateCommitsOnce() throws {
        let client = MockTextInput()
        let controller = try makeComposingController(client: client)

        controller.commitComposition(client)
        client.confirmMarkedText()
        controller.deactivateServer(client)

        XCTAssertEqual(client.committedText, "こんにちは")
        XCTAssertFalse(controller.hasPreedit)
    }

    func testCommitCompositionClearsRemainingMarkedText() throws {
        let client = MockTextInput()
        client.keepsMarkedTextOnInsert = true
        let controller = try makeComposingController(client: client)

        controller.commitComposition(client)
        client.confirmMarkedText()

        XCTAssertEqual(client.committedText, "こんにちは")
    }

    func testDeactivateServerClearsRemainingMarkedText() throws {
        let client = MockTextInput()
        client.keepsMarkedTextOnInsert = true
        let controller = try makeComposingController(client: client)

        controller.deactivateServer(client)
        client.confirmMarkedText()

        XCTAssertEqual(client.committedText, "こんにちは")
    }

    // 未確定文字列がないときに setMarkedText を送ると、選択中の文字列を消すおそれがある
    func testCommitCompositionWithoutPreeditDoesNotTouchClient() throws {
        let client = MockTextInput()
        let controller = try XCTUnwrap(AkazaInputController(server: nil, delegate: nil, client: nil))

        controller.commitComposition(client)

        XCTAssertEqual(client.committedText, "")
        XCTAssertEqual(client.setMarkedTextCount, 0)
    }

    private func makeComposingController(client: MockTextInput) throws -> AkazaInputController {
        let controller = try XCTUnwrap(AkazaInputController(server: nil, delegate: nil, client: nil))
        controller.composedHiragana = "こんにちは"
        controller.updateComposingMarkedText(client: client)
        XCTAssertEqual(client.markedText, "こんにちは")
        return controller
    }
}

private final class MockTextInput: NSObject, IMKTextInput {
    /// 確定した文字列。client が自分で確定した分も含む。
    var committedText = ""
    var markedText = ""
    var setMarkedTextCount = 0
    /// insertText のあとも未確定文字列を残す client を再現する。
    var keepsMarkedTextOnInsert = false

    func insertText(_ string: Any!, replacementRange: NSRange) {
        committedText += plainText(string)
        if !keepsMarkedTextOnInsert { markedText = "" }
    }

    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        markedText = plainText(string)
        setMarkedTextCount += 1
    }

    /// 残っている未確定文字列を、client が自分で確定する。
    func confirmMarkedText() {
        committedText += markedText
        markedText = ""
    }

    private func plainText(_ string: Any!) -> String {
        (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
    }

    func selectedRange() -> NSRange { NSRange(location: 0, length: 0) }
    func markedRange() -> NSRange {
        markedText.isEmpty
            ? NSRange(location: NSNotFound, length: 0)
            : NSRange(location: 0, length: (markedText as NSString).length)
    }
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
