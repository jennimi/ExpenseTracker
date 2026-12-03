//
//  LocalEngine.swift
//  Kira
//
//  Kira's brain: a small open model (Qwen 2.5 1.5B, 4-bit, about 1 GB) that runs on the
//  phone with MLX. It downloads once, then needs no network, key or quota, and the numbers
//  never leave the phone. It plugs into Apple's FoundationModels API, so the reply comes back
//  as a typed KiraTurn, and guided generation forces it to match that shape.
//
//  Needs a real device: MLX uses the GPU, which the Simulator doesn't have.
//

import Foundation
import FoundationModels
import HuggingFace
import MLXFoundationModels
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers

/// What the model fills in for each turn.
@Generable
struct KiraTurn {
    @Guide(description: "Kira's reply to the user: one to three short sentences, warm and concrete.")
    var reply: String

    @Guide(description: "Fill this ONLY when the user has clearly just decided to buy something or to skip it. Leave it empty while they are still thinking, asking, or being coached.")
    var decision: KiraDecision?
}

@Generable
struct KiraDecision {
    @Guide(description: "buy if they are going to spend the money. skip if they decided not to buy it and keep the money.")
    var outcome: Outcome

    @Guide(description: "A short name for the thing, like Running shoes or Lunch with Dina.")
    var title: String

    @Guide(description: "The price in whole rupiah, digits only, like 450000. 45k means 45000.")
    var amount: Int

    @Guide(description: "The best matching subcategory name from the list in the snapshot.")
    var subcategory: String

    @Generable
    enum Outcome { case buy, skip }
}

struct LocalEngine: ChatEngine {
    /// One instance for the app, so the loaded model stays in memory between messages.
    private static let model = #huggingFaceLanguageModel(
        configuration: LLMRegistry.qwen2_5_1_5b,
        capabilities: [.guidedGeneration])

    func availability() async -> ChatAvailability {
        switch await Self.model.availability {
        case .available:
            return .ready
        case .downloading:
            return .downloading(nil)
        case .unavailable(.deviceNotCapable):
            return .unavailable("This device can't run Kira's model. It needs a real iPhone, not the Simulator.")
        case .unavailable:
            return .needsDownload
        }
    }

    func download(progress: @escaping @Sendable (Double) -> Void) async throws {
        let modelID = Self.model.modelID
        let poll = Task { @MainActor in
            while !Task.isCancelled {
                if let download = MLXDownloadProgress.shared.activeDownloads.first(where: { $0.modelID == modelID }) {
                    progress(download.fractionCompleted)
                }
                try? await Task.sleep(for: .milliseconds(300))
            }
        }
        defer { poll.cancel() }
        try await Self.model.preload()
    }

    func reply(to messages: [ChatMessage], system: String) async throws -> ChatReply {
        let session = LanguageModelSession(model: Self.model, instructions: system)
        let turn = try await session.respond(to: Self.prompt(from: messages), generating: KiraTurn.self).content

        let text = turn.reply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ChatError.empty }

        var proposal: ChatProposal?
        if let decision = turn.decision {
            proposal = ChatProposal(
                kind: decision.outcome == .buy ? .expense : .saveInstead,
                title: decision.title, amount: decision.amount, subcategory: decision.subcategory)
        }
        return ChatReply(text: text, proposal: proposal)
    }

    /// The recent chat as plain text, ending with the question to answer.
    static func prompt(from messages: [ChatMessage]) -> String {
        let lines = messages.map { ($0.role == .user ? "User: " : "Kira: ") + $0.text }
        return "Conversation so far:\n" + lines.joined(separator: "\n") + "\n\nReply to the user's last message as Kira."
    }
}
