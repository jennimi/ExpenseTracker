//
//  InsightsViewModel.swift
//  Kira
//
//  Where the month's money went: Needs vs Wants, then per subcategory.
//  Saved Instead is shown on its own and never counted as spending.
//

import Foundation

@Observable
class InsightsViewModel {
    var month: Date = Month.start(of: Date())

    private(set) var expenses: [Expense] = []
    private(set) var saved: [SaveInstead] = []
    private(set) var subCategories: [SubCategory] = []
    private(set) var budget: MonthlyBudget?
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    var errorMessage: String?

    private let summary = ExpenseSummary()
    private let expenseRepo: ExpenseRepository
    private let saveInsteadRepo: SaveInsteadRepository
    private let subCategoryRepo: SubCategoryRepository
    private let budgetRepo: MonthlyBudgetRepository

    init(client: SheetsClient = .shared) {
        expenseRepo = ExpenseRepository(client: client)
        saveInsteadRepo = SaveInsteadRepository(client: client)
        subCategoryRepo = SubCategoryRepository(client: client)
        budgetRepo = MonthlyBudgetRepository(client: client)
    }

    var totalSpent: Int {
        summary.expenses(expenses, in: month).reduce(0) { $0 + $1.amount }
    }

    var needsSpent: Int {
        Int(summary.spent(expenses, subCategories: subCategories, kind: .need, in: month))
    }

    var wantsSpent: Int {
        Int(summary.spent(expenses, subCategories: subCategories, kind: .want, in: month))
    }

    var breakdown: [CategoryShare] {
        summary.breakdown(expenses, subCategories: subCategories, in: month)
    }

    var savedThisMonth: Int {
        Int(summary.totalSaved(saved, in: month))
    }

    var savedAllTime: Int {
        saved.reduce(0) { $0 + $1.amount }
    }

    /// Share of this month's spendable budget used so far; nil without a budget.
    var budgetUsed: Double? {
        guard let budget, budget.total_amount > 0 else { return nil }
        return Double(totalSpent) / Double(budget.total_amount)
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
            subCategories = try await subCategoriesTask
            let budgets = try await budgetsTask
            budget = budgets.first { Month.isSame($0.month, month) }
            hasLoaded = true
            budgetsByMonth = budgets
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Switching month needs no new fetch: everything is already loaded.
    func show(_ newMonth: Date) {
        month = Month.start(of: newMonth)
        budget = budgetsByMonth.first { Month.isSame($0.month, month) }
    }

    private var budgetsByMonth: [MonthlyBudget] = []
}
