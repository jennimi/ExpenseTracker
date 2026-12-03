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
    /// Subcategories the proposal cards pick from. Filled when Kira answers.
    private(set) var subCategories: [SubCategory] = []
    /// Messages whose card was saved, so the card shows "Saved" instead of the button.
    private(set) var savedMessageIDs: Set<UUID> = []
    var memory: String {
        didSet { KiraMemory.notes = memory }
    }

    /// How many recent messages go to the model with each question. The on-device model
    /// has a short context, so this is small.
    static let historyLimit = 10

    private let engine: any ChatEngine
    private let expenseRepo: ExpenseRepository
    private let saveInsteadRepo: SaveInsteadRepository
    private let subCategoryRepo: SubCategoryRepository
    private let budgetRepo: MonthlyBudgetRepository

    /// Pass `engine` to override the shared one (tests do).
    init(engine: (any ChatEngine)? = nil, client: SheetsClient = .shared) {
        self.engine = engine ?? ChatEngines.shared
        memory = KiraMemory.notes
        expenseRepo = ExpenseRepository(client: client)
        saveInsteadRepo = SaveInsteadRepository(client: client)
        subCategoryRepo = SubCategoryRepository(client: client)
        budgetRepo = MonthlyBudgetRepository(client: client)
    }

    /// Whether Kira's model is ready; nil until the first check finishes.
    private(set) var availability: ChatAvailability?

    func checkAvailability() async {
        if case .downloading(let fraction)? = availability, fraction != nil { return }   // our own download is running
        availability = await engine.availability()
    }

    /// Downloads the model (a one-time, roughly 1 GB download), then re-checks.
    func downloadModel() async {
        if case .downloading? = availability { return }
        availability = .downloading(0)
        errorMessage = nil
        do {
            try await engine.download { [weak self] fraction in
                Task { @MainActor in
                    if case .downloading? = self?.availability { self?.availability = .downloading(fraction) }
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        availability = await engine.availability()
    }

    var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
    }

    /// Sends `draft`, then appends Kira's answer. On failure the question stays in the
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
        savedMessageIDs = []
        errorMessage = nil
    }

    private func answer() async {
        isSending = true
        errorMessage = nil
        defer { isSending = false }
        do {
            var context = try await loadContext()
            context.notes = memory
            subCategories = context.subCategories
            let history = Array(messages.suffix(Self.historyLimit))
            let reply = try await engine.reply(to: history, system: context.systemPrompt())
            messages.append(ChatMessage(role: .model, text: reply.text, proposal: validated(reply.proposal)))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// The model's proposal, or nil when it isn't usable (no amount or no title).
    /// A wrong subcategory is fine: the card lets the user pick.
    private func validated(_ proposal: ChatProposal?) -> ChatProposal? {
        guard var proposal, proposal.amount > 0 else { return nil }
        proposal.title = proposal.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !proposal.title.isEmpty else { return nil }
        proposal.title = String(proposal.title.prefix(100))
        return proposal
    }

    /// The subcategory a proposal's name points to; falls back to the first one.
    func subCategoryID(for proposal: ChatProposal) -> UUID? {
        let name = proposal.subcategory.trimmingCharacters(in: .whitespaces).lowercased()
        return (subCategories.first { $0.name.lowercased() == name } ?? subCategories.first)?.id
    }

    /// Saves what the card shows (the user may have edited it) as an expense or a Saved Instead.
    /// Returns an error message, or nil on success.
    func save(_ proposal: ChatProposal, subCategoryID: UUID, from messageID: UUID) async -> String? {
        guard !savedMessageIDs.contains(messageID) else { return nil }
        let title = proposal.title.trimmingCharacters(in: .whitespaces)
        let today = Calendar.current.startOfDay(for: Date())
        do {
            switch proposal.kind {
            case .expense:
                try await expenseRepo.insertExpense(Expense(
                    id: UUID(), title: title, amount: proposal.amount, date: today,
                    subcategory_id: subCategoryID, icon: nil, note: nil, created_at: Date()))
            case .saveInstead:
                try await saveInsteadRepo.insertSaveInstead(SaveInstead(
                    id: UUID(), title: title, amount: proposal.amount, date: today,
                    subcategory_id: subCategoryID, created_at: Date(), note: nil))
            }
            savedMessageIDs.insert(messageID)
            return nil
        } catch {
            return error.localizedDescription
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
