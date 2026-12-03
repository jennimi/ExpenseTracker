//
//  ChatTests.swift
//  KiraTests
//
//  The chat view model, the context it builds, and the save-this card, against a scripted engine.
//

import Foundation
import Testing
@testable import Kira

@Suite("Chat", .serialized)
struct ChatTests {

    private func proposal(_ kind: ChatProposal.Kind = .expense, title: String = "Running shoes",
                          amount: Int = 450_000, subcategory: String = "Shopping") -> ChatProposal {
        ChatProposal(kind: kind, title: title, amount: amount, subcategory: subcategory)
    }

    private func makeChat(_ engine: FakeChatEngine = FakeChatEngine()) async throws
        -> (chat: ChatViewModel, engine: FakeChatEngine, sheet: SheetsClient) {
        let (_, sheet) = try await makeDemoSheet()
        KiraMemory.notes = ""
        return (ChatViewModel(engine: engine, client: sheet), engine, sheet)
    }

    // MARK: - What Kira is told

    @Test func theSnapshotHasThisMonthsNumbers() async throws {
        let (chat, engine, _) = try await makeChat()
        chat.draft = "How am I doing?"
        await chat.send()

        let system = try #require(engine.calls.first?.system)
        #expect(system.contains("Rp 4.640.000"))      // spendable budget
        #expect(system.contains("Rp 800.000"))        // spent
        #expect(system.contains("Rp 3.840.000"))      // left
        #expect(system.contains("Weekly groceries"))
        #expect(system.contains("Saved Instead this month: Rp 900.000"))
        #expect(system.contains("Days left in the month"))
        #expect(system.contains("Needs (") && system.contains("Groceries"))   // subcategory list
    }

    @Test func rememberedNotesGoIntoThePrompt() async throws {
        let (chat, engine, _) = try await makeChat()
        chat.memory = "Saving for a laptop"
        chat.draft = "Hi"
        await chat.send()
        #expect(engine.calls.first?.system.contains("Saving for a laptop") == true)
        KiraMemory.notes = ""
    }

    @Test func memoryIsKeptShort() {
        KiraMemory.notes = String(repeating: "a", count: KiraMemory.limit + 50)
        #expect(KiraMemory.notes.count == KiraMemory.limit)
        KiraMemory.notes = ""
    }

    @Test func thePromptListsTheConversation() {
        let text = LocalEngine.prompt(from: [ChatMessage(role: .user, text: "Hi"), ChatMessage(role: .model, text: "Hey")])
        #expect(text.contains("User: Hi\nKira: Hey"))
    }

    // MARK: - The conversation

    @Test func sendingAddsBothSidesOfTheConversation() async throws {
        let engine = FakeChatEngine()
        engine.answer(with: "All good!")
        let (chat, _, _) = try await makeChat(engine)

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
        let (chat, engine, _) = try await makeChat()
        chat.draft = "   \n"
        await chat.send()
        #expect(chat.messages.isEmpty)
        #expect(engine.calls.isEmpty)
    }

    @Test func aFailureKeepsTheQuestionAndRetryAsksAgain() async throws {
        let engine = FakeChatEngine()
        engine.fail(with: "Something went wrong.")
        engine.answer(with: "Back now")
        let (chat, _, _) = try await makeChat(engine)

        chat.draft = "Hello"
        await chat.send()
        #expect(chat.messages.map(\.text) == ["Hello"])
        #expect(chat.errorMessage == "Something went wrong.")

        await chat.retry()
        #expect(chat.messages.map(\.text) == ["Hello", "Back now"])
        #expect(chat.errorMessage == nil)
        #expect(engine.calls.count == 2)
    }

    @Test func onlyRecentMessagesAreSent() async throws {
        let (chat, engine, _) = try await makeChat()
        for number in 1...15 {
            chat.draft = "Question \(number)"
            await chat.send()
        }
        let last = try #require(engine.calls.last)
        #expect(last.messages.count == ChatViewModel.historyLimit)
        #expect(last.messages.last?.text == "Question 15")
    }

    @Test func clearingStartsOver() async throws {
        let (chat, _, _) = try await makeChat()
        chat.draft = "Hi"
        await chat.send()
        chat.clear()
        #expect(chat.messages.isEmpty)
    }

    @Test func theChatWaitsForTheModelDownload() async throws {
        let (chat, engine, _) = try await makeChat(FakeChatEngine(availability: .needsDownload))
        #expect(chat.availability == nil)
        await chat.checkAvailability()
        #expect(chat.availability == .needsDownload)

        await chat.downloadModel()
        #expect(chat.availability == .ready)
        #expect(engine.downloads == 1)
    }

    @Test func anUnsupportedDeviceSaysWhy() async throws {
        let (chat, _, _) = try await makeChat(FakeChatEngine(availability: .unavailable("No GPU")))
        await chat.checkAvailability()
        #expect(chat.availability == .unavailable("No GPU"))
    }

    // MARK: - The save-this card

    @Test func aDecisionComesWithACard() async throws {
        let engine = FakeChatEngine()
        engine.answer(with: "Okay, shoes it is.", proposal: proposal())
        let (chat, _, _) = try await makeChat(engine)
        chat.draft = "ok I'm buying the shoes, 450k"
        await chat.send()

        let card = try #require(chat.messages.last?.proposal)
        #expect(card.title == "Running shoes" && card.amount == 450_000)
        let shopping = try #require(chat.subCategories.first { $0.name == "Shopping" })
        #expect(chat.subCategoryID(for: card) == shopping.id)
    }

    @Test func anUnusableProposalIsDropped() async throws {
        let engine = FakeChatEngine()
        engine.answer(with: "Hmm", proposal: proposal(amount: 0))
        engine.answer(with: "Hmm", proposal: proposal(title: "   "))
        let (chat, _, _) = try await makeChat(engine)
        for _ in 1...2 {
            chat.draft = "x"
            await chat.send()
        }
        #expect(chat.messages.filter { $0.role == .model }.allSatisfy { $0.proposal == nil })
    }

    @Test func anUnknownSubcategoryFallsBackToTheFirst() async throws {
        let engine = FakeChatEngine()
        engine.answer(with: "Ok", proposal: proposal(subcategory: "Nonsense"))
        let (chat, _, _) = try await makeChat(engine)
        chat.draft = "x"
        await chat.send()
        let card = try #require(chat.messages.last?.proposal)
        #expect(chat.subCategoryID(for: card) == chat.subCategories.first?.id)
    }

    @Test func tappingSaveAddsAnExpenseOnce() async throws {
        let engine = FakeChatEngine()
        engine.answer(with: "Ok", proposal: proposal())
        let (chat, _, sheet) = try await makeChat(engine)
        chat.draft = "x"
        await chat.send()
        let message = try #require(chat.messages.last)
        let card = try #require(message.proposal)
        let id = try #require(chat.subCategoryID(for: card))
        let before = try await ExpenseRepository(client: sheet).getAllExpenses().count

        #expect(await chat.save(card, subCategoryID: id, from: message.id) == nil)
        #expect(await chat.save(card, subCategoryID: id, from: message.id) == nil)   // a second tap does nothing

        let expenses = try await ExpenseRepository(client: sheet).getAllExpenses()
        #expect(expenses.count == before + 1)
        let saved = try #require(expenses.first { $0.title == "Running shoes" })
        #expect(saved.amount == 450_000 && saved.subcategory_id == id)
        #expect(chat.savedMessageIDs.contains(message.id))
    }

    @Test func aSkipIsSavedAsSavedInstead() async throws {
        let engine = FakeChatEngine()
        engine.answer(with: "Good call", proposal: proposal(.saveInstead, title: "Headphones", amount: 1_200_000))
        let (chat, _, sheet) = try await makeChat(engine)
        chat.draft = "x"
        await chat.send()
        let message = try #require(chat.messages.last)
        let card = try #require(message.proposal)
        let expensesBefore = try await ExpenseRepository(client: sheet).getAllExpenses().count

        #expect(await chat.save(card, subCategoryID: try #require(chat.subCategoryID(for: card)), from: message.id) == nil)

        let saved = try await SaveInsteadRepository(client: sheet).getAllSaveInstead()
        #expect(saved.contains { $0.title == "Headphones" && $0.amount == 1_200_000 })
        #expect(try await ExpenseRepository(client: sheet).getAllExpenses().count == expensesBefore)   // not spending
    }

    @Test func aRejectedSaveReportsTheErrorAndCanBeRetried() async throws {
        let (chat, _, _) = try await makeChat()
        chat.draft = "x"
        await chat.send()
        let message = try #require(chat.messages.last)
        let bad = proposal(title: "", amount: 100)
        let id = try #require(chat.subCategories.first?.id)

        #expect(await chat.save(bad, subCategoryID: id, from: message.id) != nil)
        #expect(!chat.savedMessageIDs.contains(message.id))
    }
}
