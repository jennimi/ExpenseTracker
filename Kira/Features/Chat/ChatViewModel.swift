//
//  ChatViewModel.swift
//  Kira
//

import Foundation

@Observable
class ChatViewModel {
    private(set) var messages: [ChatMessage] = []
    var draft = ""
    private(set) var isSending = false
    var errorMessage: String?

    /// How many recent messages go to Gemini with each question.
    static let historyLimit = 20

    private let gemini: GeminiClient?
    private let expenseRepo: ExpenseRepository
    private let saveInsteadRepo: SaveInsteadRepository
    private let subCategoryRepo: SubCategoryRepository
    private let budgetRepo: MonthlyBudgetRepository

    /// Pass `gemini` to override the shared client (tests do).
    init(gemini: GeminiClient? = nil, client: SheetsClient = .shared) {
        self.gemini = gemini
        expenseRepo = ExpenseRepository(client: client)
        saveInsteadRepo = SaveInsteadRepository(client: client)
        subCategoryRepo = SubCategoryRepository(client: client)
        budgetRepo = MonthlyBudgetRepository(client: client)
    }

    var isConfigured: Bool { (gemini ?? .shared).isConfigured }

    var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
    }

    /// Sends `draft`, then appends Gemini's answer. On failure the question stays in the
    /// chat and `errorMessage` says why; `retry()` asks it again.
    func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isSending else { return }
        draft = ""
        messages.append(ChatMessage(role: .user, text: text))
        await answer()
    }

    func retry() async {
        guard messages.last?.role == .user, !isSending else { return }
        await answer()
    }

    func clear() {
        messages = []
        errorMessage = nil
    }

    private func answer() async {
        isSending = true
        errorMessage = nil
        defer { isSending = false }
        do {
            let context = try await loadContext()
            let history = Array(messages.suffix(Self.historyLimit))
            let reply = try await (gemini ?? .shared).reply(to: history, system: context.systemPrompt())
            messages.append(ChatMessage(role: .model, text: reply))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadContext() async throws -> ChatContext {
        async let expenses = expenseRepo.getAllExpenses()
        async let saved = saveInsteadRepo.getAllSaveInstead()
        async let subCategories = subCategoryRepo.getAllSubCategory()
        async let budgets = budgetRepo.getAllMonthlyBudget()
        let month = Month.start(of: Date())
        return ChatContext(
            month: month,
            budget: try await budgets.first { Month.isSame($0.month, month) },
            expenses: try await expenses,
            saved: try await saved,
            subCategories: try await subCategories
        )
    }
}
