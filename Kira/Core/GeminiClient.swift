//
//  GeminiClient.swift
//  Kira
//
//  Talks to the Gemini Interactions API. Each request is stateless: the whole conversation
//  is sent every time with store=false, so Google keeps nothing. The key goes in a header,
//  not the URL, so it doesn't end up in logs.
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

    static var endpoint = "https://generativelanguage.googleapis.com/v1beta/interactions"

    var apiKey: String = GeminiConfig.apiKey
    var model: String = GeminiConfig.model
    var isConfigured: Bool = GeminiConfig.isConfigured
    var session: URLSession = .shared

    /// Sends the conversation and returns the model's reply.
    func reply(to messages: [ChatMessage], system: String) async throws -> String {
        guard isConfigured else { throw GeminiError.notConfigured }

        // The API wants a bare model id ("gemini-3.8-flash"), so drop a "models/" prefix.
        let modelID = model.hasPrefix("models/") ? String(model.dropFirst("models/".count)) : model
        let body: [String: Any] = [
            "model": modelID,
            "system_instruction": system,
            "input": messages.map { message in
                [
                    "type": message.role == .user ? "user_input" : "model_output",
                    "content": [["type": "text", "text": message.text]]
                ] as [String: Any]
            },
            "store": false
        ]
        var request = URLRequest(url: URL(string: Self.endpoint)!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 60

        let (data, response) = try await session.data(for: request)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]

        if let status = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(status) {
            throw GeminiError.server(Self.errorMessage(in: json) ?? "Gemini returned HTTP \(status).")
        }

        // The reply is the "model_output" step; "thought" steps are skipped.
        let steps = json["steps"] as? [[String: Any]] ?? []
        let text = steps
            .filter { $0["type"] as? String == "model_output" }
            .flatMap { $0["content"] as? [[String: Any]] ?? [] }
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if text.isEmpty {
            if let message = Self.errorMessage(in: json) { throw GeminiError.server(message) }
            if let status = json["status"] as? String, status != "completed" {
                throw GeminiError.blocked(status.replacingOccurrences(of: "_", with: " "))
            }
            throw GeminiError.emptyReply
        }
        return text
    }

    /// Google's usual `{"error": {"message": ...}}`, or the Interaction's own `errors` list.
    private static func errorMessage(in json: [String: Any]) -> String? {
        if let message = (json["error"] as? [String: Any])?["message"] as? String { return message }
        return (json["errors"] as? [[String: Any]])?.compactMap { $0["message"] as? String }.first
    }
}
