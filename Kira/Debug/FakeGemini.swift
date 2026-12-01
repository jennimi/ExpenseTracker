//
//  FakeGemini.swift
//  Kira
//
//  A stand-in for the Gemini Interactions API, for tests and demo mode. Each client gets its own
//  handler, found by the API key it sends, so tests can run in parallel. Debug builds only.
//

#if DEBUG
import Foundation

nonisolated final class FakeGemini: @unchecked Sendable {
    struct Reply {
        var status = 200
        var json: [String: Any]
    }

    private let lock = NSLock()
    private var queue: [Reply] = []
    private var requests: [[String: Any]] = []
    private let key = "fake-\(UUID().uuidString)"
    private var fallback: String

    nonisolated(unsafe) private static var servers: [String: FakeGemini] = [:]
    private static let registryLock = NSLock()

    init(defaultAnswer: String = "This is a demo answer from Kira.") {
        fallback = defaultAnswer
        Self.registryLock.withLock { Self.servers[key] = self }
    }

    deinit { Self.registryLock.withLock { _ = Self.servers.removeValue(forKey: key) } }

    @MainActor
    func makeClient() -> GeminiClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeGeminiURLProtocol.self]
        return GeminiClient(apiKey: key, model: "fake-model", isConfigured: true,
                            session: URLSession(configuration: configuration))
    }

    /// The next request gets this answer instead of the default.
    func answer(with text: String) {
        lock.withLock { queue.append(Reply(json: Self.candidate(text))) }
    }

    func fail(status: Int, message: String) {
        lock.withLock { queue.append(Reply(status: status, json: ["error": ["message": message]])) }
    }

    func respond(with json: [String: Any]) {
        lock.withLock { queue.append(Reply(json: json)) }
    }

    /// Request bodies received so far, oldest first.
    var receivedBodies: [[String: Any]] { lock.withLock { requests } }

    fileprivate func handle(body: [String: Any]) -> Reply {
        lock.withLock {
            requests.append(body)
            return queue.isEmpty ? Reply(json: Self.candidate(fallback)) : queue.removeFirst()
        }
    }

    fileprivate static func server(for key: String) -> FakeGemini? {
        registryLock.withLock { servers[key] }
    }

    private static func candidate(_ text: String) -> [String: Any] {
        ["id": "fake-interaction", "status": "completed", "object": "interaction",
         "steps": [["type": "thought", "signature": "x"],
                   ["type": "model_output", "content": [["type": "text", "text": text]]]]]
    }
}

nonisolated final class FakeGeminiURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let key = request.value(forHTTPHeaderField: "x-goog-api-key") ?? ""
        var bodyData = request.httpBody
        if bodyData == nil, let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(buffer, count: count)
            }
            stream.close()
            bodyData = data
        }
        let body = (bodyData.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]) ?? [:]

        let reply = FakeGemini.server(for: key)?.handle(body: body)
            ?? FakeGemini.Reply(status: 403, json: ["error": ["message": "API key not valid."]])
        let data = (try? JSONSerialization.data(withJSONObject: reply.json)) ?? Data()
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
#endif
