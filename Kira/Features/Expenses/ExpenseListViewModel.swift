//
//  ExpenseListViewModel.swift
//  Kira
//
//  Entries for one month, filtered to all spending, Needs, Wants, or Saved Instead.
//

import Foundation

enum ExpenseFilter: String, CaseIterable, Identifiable, Hashable {
    case all, needs, wants, savedInstead

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All"
        case .needs: return "Needs"
        case .wants: return "Wants"
        case .savedInstead: return "Saved"
        }
    }

    var navigationTitle: String {
        switch self {
        case .all: return "Expenses"
        case .needs: return "Needs"
        case .wants: return "Wants"
        case .savedInstead: return "Saved Instead"
        }
    }
}

struct EntryDay: Identifiable {
    let day: Date
    let entries: [Entry]
    var id: Date { day }
}

@Observable
class ExpenseListViewModel {
    let month: Date
    var filter: ExpenseFilter

    private(set) var expenses: [Expense] = []
    private(set) var saved: [SaveInstead] = []
    private(set) var subCategories: [UUID: SubCategory] = [:]
    private(set) var budget: MonthlyBudget?
    var isLoading = false
    private(set) var hasLoaded = false
    var errorMessage: String?
    /// Narrows the history by title, note or subcategory. Totals and the chart ignore it.
    var searchText = ""

    private let expenseRepo: ExpenseRepository
    private let saveInsteadRepo: SaveInsteadRepository
    private let subCategoryRepo: SubCategoryRepository
    private let budgetRepo: MonthlyBudgetRepository

    init(month: Date, filter: ExpenseFilter, client: SheetsClient = .shared) {
        self.month = Month.start(of: month)
        self.filter = filter
        expenseRepo = ExpenseRepository(client: client)
        saveInsteadRepo = SaveInsteadRepository(client: client)
        subCategoryRepo = SubCategoryRepository(client: client)
        budgetRepo = MonthlyBudgetRepository(client: client)
    }

    /// Newest first, for the month and filter.
    var entries: [Entry] {
        if filter == .savedInstead {
            return saved.filter { Month.isSame($0.date, month) }.map(Entry.savedInstead)
        }
        return expenses
            .filter { Month.isSame($0.date, month) }
            .filter { expense in
                switch filter {
                case .needs: return subCategories[expense.subcategory_id]?.kind == .need
                case .wants: return subCategories[expense.subcategory_id]?.kind == .want
                default: return true
                }
            }
            .map(Entry.expense)
    }

    /// `entries` narrowed by the search text.
    var searchResults: [Entry] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return entries }
        return entries.filter { entry in
            [entry.title, entry.note ?? "", subCategory(for: entry)?.name ?? ""]
                .contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    var days: [EntryDay] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: searchResults) { calendar.startOfDay(for: $0.date) }
        return grouped
            .map { EntryDay(day: $0.key, entries: $0.value) }
            .sorted { $0.day > $1.day }
    }

    var total: Int {
        entries.reduce(0) { $0 + $1.amount }
    }

    /// The budget this filter is measured against; nil for Saved Instead (saving has no target) or no budget.
    var limit: Int? {
        guard let budget else { return nil }
        switch filter {
        case .needs: return budget.needs_amount
        case .wants: return budget.wants_amount
        case .all: return budget.total_amount
        case .savedInstead: return nil
        }
    }

    var remaining: Int? {
        limit.map { $0 - total }
    }

    /// Per subcategory, biggest first. Each share is out of the limit when there is one
    /// (so what's left over is its own slice), otherwise out of what was spent.
    var shares: [CategoryShare] {
        let grouped = Dictionary(grouping: entries, by: \.subcategoryID)
        let denominator = Double(max(limit ?? 0, total))
        guard denominator > 0 else { return [] }
        return grouped.map { id, items in
            let amount = items.reduce(0) { $0 + $1.amount }
            let sub = subCategories[id]
            return CategoryShare(
                id: id,
                name: sub?.name ?? "Uncategorised",
                icon: sub?.icon ?? "square.grid.2x2.fill",
                kind: sub?.kind,
                amount: amount,
                share: Double(amount) / denominator
            )
        }
        .sorted { ($0.amount, $1.name) > ($1.amount, $0.name) }
    }

    func subCategory(for entry: Entry) -> SubCategory? {
        subCategories[entry.subcategoryID]
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let expensesTask = expenseRepo.getAllExpenses()
            async let savedTask = saveInsteadRepo.getAllSaveInstead()
            async let subCategoriesTask = subCategoryRepo.getAllSubCategory()
            async let budgetsTask = budgetRepo.getAllMonthlyBudget()
            expenses = try await expensesTask
            saved = try await savedTask
            subCategories = Dictionary(uniqueKeysWithValues: try await subCategoriesTask.map { ($0.id, $0) })
            let month = month
            budget = try await budgetsTask.first { Month.isSame($0.month, month) }
            hasLoaded = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Removes the entry from the sheet, then from the list. Returns true on success.
    func delete(_ entry: Entry) async -> Bool {
        do {
            switch entry {
            case .expense(let expense):
                try await expenseRepo.deleteExpense(id: expense.id)
                expenses.removeAll { $0.id == expense.id }
            case .savedInstead(let item):
                try await saveInsteadRepo.deleteSaveInstead(id: item.id)
                saved.removeAll { $0.id == item.id }
            }
            return true
        } catch {
            errorMessage = "Failed to delete: \(error.localizedDescription)"
            return false
        }
    }
}
