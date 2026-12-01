//
//  ChatTests.swift
//  KiraTests
//
//  The Gemini client and the chat view model, against a stand-in for Gemini.
//

import Foundation
import Testing
@testable import Kira

@Suite("Chat")
struct ChatTests {

    private func steps(of body: [String: Any]) -> [[String: Any]] {
        body["input"] as? [[String: Any]] ?? []
    }

    private func text(of body: [String: Any], at index: Int) -> String? {
        (steps(of: body)[index]["content"] as? [[String: Any]])?.first?["text"] as? String
    }

    private func systemPrompt(of body: [String: Any]?) -> String? {
        body?["system_instruction"] as? String
    }

    @Test func clientSendsTheConversationAndReturnsTheReply() async throws {
        let fake = FakeGemini()
        fake.answer(with: "  Hello there  ")
        let gemini = fake.makeClient()

        let reply = try await gemini.reply(
            to: [ChatMessage(role: .user, text: "Hi"), ChatMessage(role: .model, text: "Hey"), ChatMessage(role: .user, text: "How am I doing?")],
            system: "Be kind")

        #expect(reply == "Hello there")
        let body = try #require(fake.receivedBodies.first)
        #expect(body["model"] as? String == "fake-model")
        #expect(body["store"] as? Bool == false)   // nothing is kept on Google's side
        #expect(systemPrompt(of: body) == "Be kind")
        #expect(steps(of: body).map { $0["type"] as? String } == ["user_input", "model_output", "user_input"])
        #expect(text(of: body, at: 2) == "How am I doing?")
    }

    @Test func clientReportsTheServersMessage() async throws {
        let fake = FakeGemini()
        fake.fail(status: 429, message: "Quota exceeded")
        await #expect(throws: GeminiError.self) {
            try await fake.makeClient().reply(to: [ChatMessage(role: .user, text: "Hi")], system: "")
        }
        fake.fail(status: 400, message: "API key not valid")
        do {
            _ = try await fake.makeClient().reply(to: [ChatMessage(role: .user, text: "Hi")], system: "")
            Issue.record("Expected an error")
        } catch {
            #expect(error.localizedDescription == "API key not valid")
        }
    }

    @Test func clientExplainsABlockedOrEmptyAnswer() async throws {
        let fake = FakeGemini()
        fake.respond(with: ["status": "failed", "steps": []])
        do {
            _ = try await fake.makeClient().reply(to: [ChatMessage(role: .user, text: "Hi")], system: "")
            Issue.record("Expected an error")
        } catch {
            #expect(error.localizedDescription.contains("failed"))
        }
        fake.respond(with: ["status": "failed", "errors": [["code": "x", "message": "Model unavailable"]]])
        do {
            _ = try await fake.makeClient().reply(to: [ChatMessage(role: .user, text: "Hi")], system: "")
            Issue.record("Expected an error")
        } catch {
            #expect(error.localizedDescription == "Model unavailable")
        }
        fake.respond(with: [:])
        await #expect(throws: GeminiError.self) {
            try await fake.makeClient().reply(to: [ChatMessage(role: .user, text: "Hi")], system: "")
        }
    }

    @Test func aModelsPrefixIsDropped() async throws {
        let fake = FakeGemini()
        var gemini = fake.makeClient()
        gemini.model = "models/gemini-3.8-flash"
        _ = try await gemini.reply(to: [ChatMessage(role: .user, text: "Hi")], system: "")
        #expect(fake.receivedBodies.first?["model"] as? String == "gemini-3.8-flash")
    }

    @Test func anUnconfiguredClientNeverCallsOut() async {
        var gemini = GeminiClient()
        gemini.isConfigured = false
        await #expect(throws: GeminiError.self) {
            try await gemini.reply(to: [ChatMessage(role: .user, text: "Hi")], system: "")
        }
    }

    @Test func theSnapshotHasThisMonthsNumbers() async throws {
        let (_, sheet) = try await makeDemoSheet()
        let fake = FakeGemini()
        let chat = ChatViewModel(gemini: fake.makeClient(), client: sheet)
        chat.draft = "How am I doing?"
        await chat.send()

        let system = try #require(systemPrompt(of: fake.receivedBodies.first))
        #expect(system.contains("Rp 4.640.000"))      // spendable budget
        #expect(system.contains("Rp 800.000"))        // spent
        #expect(system.contains("Rp 3.840.000"))      // left
        #expect(system.contains("Weekly groceries"))
        #expect(system.contains("Saved Instead this month: Rp 900.000"))
    }

    @Test func sendingAddsBothSidesOfTheConversation() async throws {
        let (_, sheet) = try await makeDemoSheet()
        let fake = FakeGemini()
        fake.answer(with: "All good!")
        let chat = ChatViewModel(gemini: fake.makeClient(), client: sheet)

        chat.draft = "  Hi  "
        #expect(chat.canSend)
        await chat.send()

        #expect(chat.messages.map(\.text) == ["Hi", "All good!"])
        #expect(chat.messages.map(\.role) == [.user, .model])
        #expect(chat.draft.isEmpty)
        #expect(chat.errorMessage == nil)
        #expect(!chat.canSend)
    }

    @Test func aBlankMessageIsNotSent() async throws {
        let (_, sheet) = try await makeDemoSheet()
        let fake = FakeGemini()
        let chat = ChatViewModel(gemini: fake.makeClient(), client: sheet)
        chat.draft = "   \n"
        await chat.send()
        #expect(chat.messages.isEmpty)
        #expect(fake.receivedBodies.isEmpty)
    }

    @Test func aFailureKeepsTheQuestionAndRetryAsksAgain() async throws {
        let (_, sheet) = try await makeDemoSheet()
        let fake = FakeGemini()
        fake.fail(status: 503, message: "Overloaded")
        fake.answer(with: "Back now")
        let chat = ChatViewModel(gemini: fake.makeClient(), client: sheet)

        chat.draft = "Hello"
        await chat.send()
        #expect(chat.messages.map(\.text) == ["Hello"])
        #expect(chat.errorMessage == "Overloaded")

        await chat.retry()
        #expect(chat.messages.map(\.text) == ["Hello", "Back now"])
        #expect(chat.errorMessage == nil)
        #expect(fake.receivedBodies.count == 2)
    }

    @Test func onlyRecentMessagesAreSent() async throws {
        let (_, sheet) = try await makeDemoSheet()
        let fake = FakeGemini()
        let chat = ChatViewModel(gemini: fake.makeClient(), client: sheet)
        for number in 1...15 {
            chat.draft = "Question \(number)"
            await chat.send()
        }
        let last = try #require(fake.receivedBodies.last)
        #expect(steps(of: last).count == ChatViewModel.historyLimit)
        #expect(text(of: last, at: ChatViewModel.historyLimit - 1) == "Question 15")
    }

    @Test func clearingStartsOver() async throws {
        let (_, sheet) = try await makeDemoSheet()
        let chat = ChatViewModel(gemini: FakeGemini().makeClient(), client: sheet)
        chat.draft = "Hi"
        await chat.send()
        chat.clear()
        #expect(chat.messages.isEmpty)
    }
}
