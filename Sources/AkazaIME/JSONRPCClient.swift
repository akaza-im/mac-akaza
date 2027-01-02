import Foundation

struct ConvertCandidate: Decodable {
    let surface: String
    let yomi: String
    let cost: Float
}

typealias ConvertResult = [[ConvertCandidate]]

struct KBestPath: Decodable {
    let segments: [[ConvertCandidate]]
    let cost: Float
    /// 打ち間違いを直して変換した結果なら、直した入力。打ったとおりに変換した結果なら nil
    var correction: TypoCorrection?
    /// 最後の文節が絵文字なら、そのショートコード
    var emoji: EmojiShortcode?
}

struct EmojiShortcode: Decodable, Equatable {
    let shortcode: String
    /// 「:eyes:」のように、「:」で閉じているか
    let closed: Bool
}

struct TypoCorrection: Decodable, Equatable {
    let romaji: String
    let yomi: String
}

/// 打ち間違いを直すために、読みと一緒に akaza-server に渡す入力
struct TypedRomaji {
    let romaji: String
    /// ローマ字テーブルの JSON ファイルのパス
    let tablePath: String
    let commaPeriod: Bool
}

struct UserDictEntry: Decodable {
    let yomi: String
    let surfaces: [String]
}

struct ForgetResult: Decodable {
    /// 学習した内容がなければ false
    let forgotten: Bool
}

struct ModelInfo: Decodable {
    let akazaDataVersion: String?
    let buildTimestamp: String?

    enum CodingKeys: String, CodingKey {
        case akazaDataVersion = "akaza_data_version"
        case buildTimestamp = "build_timestamp"
    }
}

class JSONRPCClient {
    private let serverProcess: AkazaServerProcess
    private var nextID = 1
    private let requestQueue = DispatchQueue(label: "im.akaza.jsonrpc.request")
    private var readerQueue: DispatchQueue?

    private let lock = NSLock()
    private var pendingRequests: [Int: (Data?) -> Void] = [:]
    /// いま応答を読んでいるパイプ。再起動前のパイプと区別するために持つ
    private var currentStdout: Pipe?

    init(serverProcess: AkazaServerProcess) {
        self.serverProcess = serverProcess
        self.serverProcess.onRestart = { [weak self] in
            self?.startReaderLoop()
        }
    }

    /// メインスレッドから呼ぶこと。
    func startReaderLoop() {
        ServerReadiness.shared.markNotReady()
        guard let stdout = serverProcess.stdoutPipe else { return }

        // 前のプロセスに送ったリクエストには、もう応答が来ない
        failAllPending(replacingStdoutWith: stdout)

        let queue = DispatchQueue(label: "im.akaza.jsonrpc.reader")
        self.readerQueue = queue

        queue.async { [weak self] in
            let handle = stdout.fileHandleForReading
            var buffer = Data()

            while true {
                let chunk = handle.availableData
                if chunk.isEmpty {
                    // EOF - server terminated
                    self?.failAllPending(ofStdout: stdout)
                    break
                }
                buffer.append(chunk)

                // Process complete lines
                while let newlineRange = buffer.range(of: Data([0x0A])) {
                    let lineData = buffer.subdata(in: buffer.startIndex..<newlineRange.lowerBound)
                    buffer.removeSubrange(buffer.startIndex...newlineRange.lowerBound)

                    guard !lineData.isEmpty else { continue }
                    self?.handleResponse(lineData)
                }
            }
        }

        waitUntilReady(stdout: stdout)
    }

    /// akaza-server は辞書とモデルを読み込んでからリクエストを読み始めるので、
    /// 最初の応答が返ったら変換できる。
    private func waitUntilReady(stdout: Pipe) {
        sendRequest(method: "ping", params: [:]) { [weak self] data in
            guard data != nil else { return }
            DispatchQueue.main.async {
                // 応答を受け取ったあとに再起動していたら、新しいプロセスの応答を待つ
                guard let self = self, self.serverProcess.stdoutPipe === stdout else { return }
                NSLog("AkazaIME: akaza-server is ready")
                ServerReadiness.shared.markReady()
            }
        }
    }

    func modelInfoSync() -> ModelInfo? {
        guard let data = sendRequestSync(method: "model_info", params: [:]) else { return nil }
        do {
            return try JSONDecoder().decode(ModelInfo.self, from: data)
        } catch {
            NSLog("AkazaIME: failed to decode model_info result: \(error)")
            return nil
        }
    }

    func learnAsync(candidates: [(surface: String, yomi: String)], context: LeftContext) {
        let params: [String: Any] = [
            "candidates": Self.wordParams(candidates),
            "context": Self.wordParams(context.words)
        ]
        sendRequest(method: "learn", params: params) { _ in }
    }

    /// 単語について学習した内容を忘れる。失敗したら completion に nil を渡す。
    func forgetAsync(surface: String, yomi: String, completion: @escaping (ForgetResult?) -> Void) {
        sendRequest(method: "forget", params: ["surface": surface, "yomi": yomi]) { data in
            let result = data.flatMap { try? JSONDecoder().decode(ForgetResult.self, from: $0) }
            DispatchQueue.main.async { completion(result) }
        }
    }

    private static func wordParams(_ words: [(surface: String, yomi: String)]) -> [[String: String]] {
        words.map { ["surface": $0.surface, "yomi": $0.yomi] }
    }

    func userDictListSync() -> [UserDictEntry]? {
        guard let data = sendRequestSync(method: "user_dict_list", params: [:]) else { return nil }
        do {
            return try JSONDecoder().decode([UserDictEntry].self, from: data)
        } catch {
            NSLog("AkazaIME: failed to decode user_dict_list result: \(error)")
            return nil
        }
    }

    func userDictAddSync(yomi: String, surface: String) -> Bool {
        let params: [String: Any] = ["yomi": yomi, "surface": surface]
        return sendRequestSync(method: "user_dict_add", params: params) != nil
    }

    func userDictDeleteSync(yomi: String, surface: String) -> Bool {
        let params: [String: Any] = ["yomi": yomi, "surface": surface]
        return sendRequestSync(method: "user_dict_delete", params: params) != nil
    }

    @discardableResult
    func convertAsync(
        yomi: String, forceRanges: [[Int]]? = nil, context: LeftContext, completion: @escaping (ConvertResult?) -> Void
    ) -> Int {
        var params: [String: Any] = ["yomi": yomi, "context": Self.wordParams(context.words)]
        if let forceRanges = forceRanges {
            params["force_ranges"] = forceRanges
        }
        return sendRequest(method: "convert", params: params) { data in
            guard let data = data else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            do {
                let result = try JSONDecoder().decode(ConvertResult.self, from: data)
                DispatchQueue.main.async { completion(result) }
            } catch {
                NSLog("AkazaIME: failed to decode convert result: \(error)")
                DispatchQueue.main.async { completion(nil) }
            }
        }
    }

    /// typed を渡すと、打ち間違いを直せたときに、直した変換結果を先頭に加えて返す。
    /// emojiRomaji を渡すと、末尾の「:eyes」に当てはまる絵文字を加えて返す。
    @discardableResult
    func convertKBestAsync(
        yomi: String, maxPaths: Int, context: LeftContext, typed: TypedRomaji? = nil, emojiRomaji: String? = nil,
        completion: @escaping ([KBestPath]?) -> Void
    ) -> Int {
        var params: [String: Any] = ["yomi": yomi, "k": maxPaths, "context": Self.wordParams(context.words)]
        if let typed = typed {
            params["typed"] = [
                "romaji": typed.romaji, "table": typed.tablePath, "comma_period": typed.commaPeriod
            ] as [String: Any]
        }
        if let emojiRomaji = emojiRomaji {
            params["emoji_romaji"] = emojiRomaji
        }
        return sendRequest(method: "convert_k_best", params: params) { data in
            guard let data = data else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            do {
                let paths = try JSONDecoder().decode([KBestPath].self, from: data)
                DispatchQueue.main.async { completion(paths) }
            } catch {
                NSLog("AkazaIME: failed to decode convert_k_best result: \(error)")
                DispatchQueue.main.async { completion(nil) }
            }
        }
    }

    func cancelRequest(id: Int) {
        _ = lock.withLock { pendingRequests.removeValue(forKey: id) }
    }

    @discardableResult
    private func sendRequest(method: String, params: [String: Any], completion: @escaping (Data?) -> Void) -> Int {
        let requestID = requestQueue.sync { () -> Int in
            let id = self.nextID
            self.nextID += 1
            return id
        }

        lock.withLock { pendingRequests[requestID] = completion }

        let request: [String: Any] = [
            "jsonrpc": "2.0",
            "id": requestID,
            "method": method,
            "params": params
        ]

        requestQueue.async { [weak self] in
            guard let self = self,
                  let stdin = self.serverProcess.stdinPipe else {
                self?.completePending(id: requestID, data: nil)
                return
            }

            do {
                var data = try JSONSerialization.data(withJSONObject: request)
                data.append(0x0A)
                try stdin.fileHandleForWriting.write(contentsOf: data)
            } catch {
                NSLog("AkazaIME: failed to write JSON-RPC request: \(error)")
                self.completePending(id: requestID, data: nil)
            }
        }

        return requestID
    }

    private func sendRequestSync(method: String, params: [String: Any]) -> Data? {
        let semaphore = DispatchSemaphore(value: 0)
        var resultData: Data?

        let requestID = sendRequest(method: method, params: params) { data in
            resultData = data
            semaphore.signal()
        }

        let timeout = semaphore.wait(timeout: .now() + 1.0)
        if timeout == .timedOut {
            NSLog("AkazaIME: JSON-RPC request timed out (id=\(requestID))")
            _ = lock.withLock { pendingRequests.removeValue(forKey: requestID) }
            return nil
        }

        return resultData
    }

    private func handleResponse(_ data: Data) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["id"] as? Int else {
            return
        }

        if let result = json["result"] {
            if JSONSerialization.isValidJSONObject(result),
               let resultData = try? JSONSerialization.data(withJSONObject: result) {
                completePending(id: id, data: resultData)
            } else {
                completePending(id: id, data: nil)
            }
        } else {
            if let error = json["error"] as? [String: Any] {
                NSLog("AkazaIME: JSON-RPC error (id=\(id)): \(error)")
            }
            completePending(id: id, data: nil)
        }
    }

    private func completePending(id: Int, data: Data?) {
        let callback = lock.withLock { pendingRequests.removeValue(forKey: id) }
        callback?(data)
    }

    /// 終了したプロセスに送ったリクエストを失敗させる。
    /// 再起動のあとで古いパイプの終端を読んだときは、新しいプロセスへのリクエストが対象になってしまうので何もしない。
    private func failAllPending(ofStdout stdout: Pipe) {
        let callbacks = lock.withLock { currentStdout === stdout ? takeAllPending() : [] }
        callbacks.forEach { $0(nil) }
    }

    private func failAllPending(replacingStdoutWith stdout: Pipe) {
        let callbacks = lock.withLock { () -> [(Data?) -> Void] in
            currentStdout = stdout
            return takeAllPending()
        }
        callbacks.forEach { $0(nil) }
    }

    /// lock を取ってから呼ぶこと。
    private func takeAllPending() -> [(Data?) -> Void] {
        let all = Array(pendingRequests.values)
        pendingRequests.removeAll()
        return all
    }
}
