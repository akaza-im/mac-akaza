import Cocoa
import InputMethodKit
import XCTest

@testable import AkazaIME

/// akaza-server が辞書を準備している間の動作を確かめる。
final class ServerReadinessTests: XCTestCase {
    override func setUp() {
        ServerReadiness.shared.markNotReady()
        AkazaInputController.candidateWindow.hide()
    }

    override func tearDown() {
        ServerReadiness.shared.markNotReady()
        AkazaInputController.candidateWindow.hide()
    }

    func testBecomesReadyAfterFirstResponse() throws {
        let (process, client) = makeClient()
        client.startReaderLoop()

        let requestID = try readRequestID(from: process)
        XCTAssertFalse(ServerReadiness.shared.isReady)

        let ready = expectation(forNotification: .akazaServerDidBecomeReady, object: nil)
        try respond(to: requestID, on: process)
        wait(for: [ready], timeout: 5)
        XCTAssertTrue(ServerReadiness.shared.isReady)
    }

    // 再起動の直後に古いパイプの終端を読んでも、新しいプロセスの準備完了を見落とさない
    func testRestartWaitsForNewServer() throws {
        let (process, client) = makeClient()
        client.startReaderLoop()
        _ = try readRequestID(from: process)
        let oldStdout = try XCTUnwrap(process.stdoutPipe)

        process.stdinPipe = Pipe()
        process.stdoutPipe = Pipe()
        client.startReaderLoop()
        let requestID = try readRequestID(from: process)
        try oldStdout.fileHandleForWriting.close()
        Thread.sleep(forTimeInterval: 0.2)
        XCTAssertFalse(ServerReadiness.shared.isReady)

        let ready = expectation(forNotification: .akazaServerDidBecomeReady, object: nil)
        try respond(to: requestID, on: process)
        wait(for: [ready], timeout: 5)
    }

    // 落ちてから起動し直すまでに Space を押したら、新しいプロセスの準備ができてから 1 回だけ変換する
    func testSpaceBeforeRestartIsPostponedUntilNewServerIsReady() throws {
        let (process, client) = makeClient()
        client.startReaderLoop()
        let firstReady = expectation(forNotification: .akazaServerDidBecomeReady, object: nil)
        try respond(to: readRequestID(from: process), on: process)
        wait(for: [firstReady], timeout: 5)

        process.disconnect()
        XCTAssertFalse(ServerReadiness.shared.isReady)

        let input = MockTextInput()
        let controller = try makeController()
        type("か", controller: controller, client: input)
        XCTAssertTrue(controller.handle(makeKeyDownEvent(characters: " ", keyCode: 49), client: input))
        XCTAssertNotNil(controller.actionWhenServerReady)
        // テストでは変換できないので、呼ばれた回数だけを数える
        var count = 0
        controller.actionWhenServerReady = { count += 1 }

        process.stdinPipe = Pipe()
        process.stdoutPipe = Pipe()
        client.startReaderLoop()
        let secondReady = expectation(forNotification: .akazaServerDidBecomeReady, object: nil)
        try respond(to: readRequestID(from: process), on: process)
        wait(for: [secondReady], timeout: 5)
        controller.handleServerDidBecomeReady()
        controller.handleServerDidBecomeReady()
        XCTAssertEqual(count, 1)
    }

    // 落ちる直前に返った ping の応答が遅れて届いても、準備完了に戻さない
    func testLateResponseAfterDisconnectIsIgnored() throws {
        let (process, client) = makeClient()
        client.startReaderLoop()
        let requestID = try readRequestID(from: process)
        let stdout = try XCTUnwrap(process.stdoutPipe)

        process.disconnect()
        let response = "{\"jsonrpc\":\"2.0\",\"id\":\(requestID),\"result\":{}}\n"
        try stdout.fileHandleForWriting.write(contentsOf: Data(response.utf8))
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))

        XCTAssertFalse(ServerReadiness.shared.isReady)
    }

    func testHiraganaCanBeTypedAndCommittedWhileLoading() throws {
        let client = MockTextInput()
        let controller = try makeController()

        type("か", controller: controller, client: client)
        XCTAssertEqual(controller.composedHiragana, "か")
        XCTAssertFalse(AkazaInputController.candidateWindow.isVisible)

        XCTAssertTrue(controller.handle(makeKeyDownEvent(characters: "\r", keyCode: 36), client: client))
        XCTAssertEqual(client.insertedTexts, ["か"])
    }

    func testSpaceWhileLoadingShowsNoticeAndKeepsPreedit() throws {
        let client = MockTextInput()
        let controller = try makeController()

        type("か", controller: controller, client: client)
        XCTAssertTrue(controller.handle(makeKeyDownEvent(characters: " ", keyCode: 49), client: client))
        XCTAssertEqual(controller.composedHiragana, "か")
        XCTAssertNotNil(controller.actionWhenServerReady)
        XCTAssertTrue(AkazaInputController.candidateWindow.isVisible)

        // 入力を続けると、お知らせは消える
        type("き", controller: controller, client: client)
        XCTAssertEqual(controller.composedHiragana, "かき")
        XCTAssertFalse(AkazaInputController.candidateWindow.isVisible)
    }

    func testEscapeAfterSpaceHidesNotice() throws {
        let client = MockTextInput()
        let controller = try makeController()

        type("か", controller: controller, client: client)
        _ = controller.handle(makeKeyDownEvent(characters: " ", keyCode: 49), client: client)
        _ = controller.handle(makeKeyDownEvent(characters: "\u{1B}", keyCode: 53), client: client)

        XCTAssertFalse(controller.hasPreedit)
        XCTAssertFalse(AkazaInputController.candidateWindow.isVisible)
    }

    func testPostponedActionRunsOnceWhenReady() throws {
        let controller = try makeController()
        var count = 0
        controller.composedHiragana = "か"
        controller.actionWhenServerReady = { count += 1 }

        controller.handleServerDidBecomeReady()
        controller.handleServerDidBecomeReady()

        XCTAssertEqual(count, 1)
    }

    func testPostponedActionIsSkippedAfterCommit() throws {
        let controller = try makeController()
        var count = 0
        controller.actionWhenServerReady = { count += 1 }

        controller.handleServerDidBecomeReady()

        XCTAssertEqual(count, 0)
    }

    private func makeClient() -> (AkazaServerProcess, JSONRPCClient) {
        let process = AkazaServerProcess()
        process.stdinPipe = Pipe()
        process.stdoutPipe = Pipe()
        return (process, JSONRPCClient(serverProcess: process))
    }

    private func readRequestID(from process: AkazaServerProcess) throws -> Int {
        let data = try XCTUnwrap(process.stdinPipe).fileHandleForReading.availableData
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["method"] as? String, "ping")
        return try XCTUnwrap(json["id"] as? Int)
    }

    private func respond(to requestID: Int, on process: AkazaServerProcess) throws {
        let response = "{\"jsonrpc\":\"2.0\",\"id\":\(requestID),\"result\":{}}\n"
        try XCTUnwrap(process.stdoutPipe).fileHandleForWriting.write(contentsOf: Data(response.utf8))
    }

    private func makeController() throws -> AkazaInputController {
        try XCTUnwrap(AkazaInputController(server: nil, delegate: nil, client: nil))
    }

    /// テストではローマ字の変換表を読み込めないので、かなを直接入力する。
    private func type(_ text: String, controller: AkazaInputController, client: MockTextInput) {
        for char in text {
            XCTAssertTrue(controller.handle(makeKeyDownEvent(characters: String(char), keyCode: 0), client: client))
        }
    }

    private func makeKeyDownEvent(
        characters: String,
        keyCode: UInt16,
        flags: NSEvent.ModifierFlags = []
    ) -> NSEvent {
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: flags,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: keyCode
        ) else {
            fatalError("failed to create NSEvent")
        }
        return event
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
