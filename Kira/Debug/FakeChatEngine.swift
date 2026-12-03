//
//  FakeChatEngine.swift
//  Kira
//
//  A scripted stand-in for the on-device model, for tests and demo mode. Debug builds only.
//

#if DEBUG
import Foundation

nonisolated final class FakeChatEngine: ChatEngine, @unchecked Sendable {
    struct Call {
        var messages: [ChatMessage]
        var system: String
    }

    private let lock = NSLock()
    private var queue: [Result<ChatReply, Error>] = []
    private var recorded: [Call] = []
    private let fallback: String
    private let status: ChatAvailability
    private(set) var downloads = 0

    init(defaultAnswer: String = "This is a demo answer from Kira.", availability: ChatAvailability = .ready) {
        fallback = defaultAnswer
        status = availability
    }

    func availability() async -> ChatAvailability {
        lock.withLock { downloads > 0 ? .ready : status }
    }

    func download(progress: @escaping @Sendable (Double) -> Void) async throws {
        progress(0.5)
        lock.withLock { downloads += 1 }
    }

    /// The next question gets this answer instead of the default.
    func answer(with text: String, proposal: ChatProposal? = nil) {
        lock.withLock { queue.append(.success(ChatReply(text: text, proposal: proposal))) }
    }

    func fail(with message: String) {
        lock.withLock { queue.append(.failure(NSError(domain: "Fake", code: 1, userInfo: [NSLocalizedDescriptionKey: message]))) }
    }

    /// Everything the chat has asked so far, oldest first.
    var calls: [Call] { lock.withLock { recorded } }

    func reply(to messages: [ChatMessage], system: String) async throws -> ChatReply {
        let next: Result<ChatReply, Error> = lock.withLock {
            recorded.append(Call(messages: messages, system: system))
            return queue.isEmpty ? .success(ChatReply(text: fallback)) : queue.removeFirst()
        }
        return try next.get()
    }
}
#endif
