//
//  GeminiClient.swift
//  Kira
//
//  Talks to the Gemini API (generateContent). The key goes in a header, not the URL,
//  so it doesn't end up in logs.
//

import Foundation

enum GeminiError: LocalizedError {
    case notConfigured
    case server(String)
    case blocked(String)
    case emptyReply

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Gemini is not configured. Set the API key in Core/GeminiConfig.swift."
        case .server(let message): return message
        case .blocked(let reason): return "Gemini didn't answer (\(reason))."
        case .emptyReply: return "Gemini sent an empty reply."
        }
    }
}

struct ChatMessage: Identifiable, Equatable {
    enum Role: String { case user, model }

    let id = UUID()
    let role: Role
    let text: String
}

struct GeminiClient {
    /// The client the app uses. Demo mode and tests swap in a stubbed one.
    static var shared = GeminiClient()

    static var baseURL = "https://generativelanguage.googleapis.com/v1beta/models/"

    var apiKey: String = GeminiConfig.apiKey
    var model: String = GeminiConfig.model
    var isConfigured: Bool = GeminiConfig.isConfigured
    var session: URLSession = .shared

    /// Sends the conversation and returns the model's reply.
    func reply(to messages: [ChatMessage], system: String) async throws -> String {
        guard isConfigured else { throw GeminiError.notConfigured }

        let body: [String: Any] = [
            "system_instruction": ["parts": [["text": system]]],
            "contents": messages.map { ["role": $0.role.rawValue, "parts": [["text": $0.text]]] }
        ]
        var request = URLRequest(url: URL(string: "\(Self.baseURL)\(model):generateContent")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 60

        let (data, response) = try await session.data(for: request)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]

        if let status = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(status) {
            let message = (json["error"] as? [String: Any])?["message"] as? String
            throw GeminiError.server(message ?? "Gemini returned HTTP \(status).")
        }

        let candidate = (json["candidates"] as? [[String: Any]])?.first
        let parts = (candidate?["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
        let text = parts.compactMap { $0["text"] as? String }.joined().trimmingCharacters(in: .whitespacesAndNewlines)

        if text.isEmpty {
            if let reason = (json["promptFeedback"] as? [String: Any])?["blockReason"] as? String
                ?? candidate?["finishReason"] as? String {
                throw GeminiError.blocked(reason.lowercased())
            }
            throw GeminiError.emptyReply
        }
        return text
    }
}
