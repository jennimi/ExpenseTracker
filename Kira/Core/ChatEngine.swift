//
//  ChatEngine.swift
//  Kira
//
//  What the chat talks to. The app uses the on-device model (OnDeviceEngine); tests and demo
//  mode swap in a scripted one. An engine returns Kira's words, and sometimes a proposal:
//  something the user decided to buy or skip, for them to confirm with a tap.
//

import Foundation

struct ChatMessage: Identifiable, Equatable {
    enum Role: String { case user, model }

    let id = UUID()
    let role: Role
    let text: String
    /// A "save this?" card Kira attached to its reply. Never saved without a tap.
    var proposal: ChatProposal?
}

struct ChatProposal: Equatable {
    enum Kind: String { case expense, saveInstead }

    var kind: Kind
    var title: String
    var amount: Int
    /// The subcategory's name as the model wrote it; the card matches it to a real one.
    var subcategory: String
}

struct ChatReply: Equatable {
    var text: String
    var proposal: ChatProposal?
}

enum ChatError: LocalizedError {
    case empty

    var errorDescription: String? {
        switch self {
        case .empty: return "Kira sent an empty reply."
        }
    }
}

/// Whether the engine can answer right now. Kira's model is a one-time download.
enum ChatAvailability: Equatable {
    case ready
    case needsDownload
    /// Being downloaded; the fraction (0 to 1) when known.
    case downloading(Double?)
    /// Can't work on this device; the reason is shown instead of the chat.
    case unavailable(String)
}

protocol ChatEngine: Sendable {
    func availability() async -> ChatAvailability
    /// Downloads the model, reporting progress from 0 to 1.
    func download(progress: @escaping @Sendable (Double) -> Void) async throws
    func reply(to messages: [ChatMessage], system: String) async throws -> ChatReply
}

/// The engine the app uses. Demo mode swaps in a scripted one.
enum ChatEngines {
    nonisolated(unsafe) static var shared: any ChatEngine = LocalEngine()
}
