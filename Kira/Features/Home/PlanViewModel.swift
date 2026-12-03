//
//  PlanViewModel.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 22/10/26.
//

import Foundation

@Observable
class PlanViewModel {
    var totalSpent: Double = 0
    var monthlyBudget: MonthlyBudget?
    var needsSpent: Double = 0
    var wantsSpent: Double = 0
    var needsRemaining: Double = 0
    var wantsRemaining: Double = 0
    var savedThisMonth: Double = 0
    var recentExpenses: [Expense] = []
    var subCategories: [UUID: SubCategory] = [:]
    var currentMonth: Date = Month.start(of: Date())
    var isLoading: Bool = false
    /// False until the first load finishes, so "no budget" isn't shown while loading.
    var hasLoaded: Bool = false
    /// The month the numbers on screen belong to.
    private(set) var loadedMonth: Date?
    var errorMessage: String?

    /// The numbers on screen are for `currentMonth`.
    var hasLoadedCurrentMonth: Bool {
        loadedMonth.map { Month.isSame($0, currentMonth) } ?? false
    }

    /// First load, or a different month is loading: show placeholders rather than old or zero numbers.
    /// A pull-to-refresh of the same month keeps the numbers.
    var showsPlaceholder: Bool {
        isLoading && !hasLoadedCurrentMonth
    }

    var totalRemaining: Double {
        Double(monthlyBudget?.total_amount ?? 0) - totalSpent
    }

    private let expenseSummary = ExpenseSummary()
    private let budgetRepo: MonthlyBudgetRepository
    private let expenseRepo: ExpenseRepository
    private let subCategoryRepo: SubCategoryRepository
    private let saveInsteadRepo: SaveInsteadRepository

    init(client: SheetsClient = .shared) {
        budgetRepo = MonthlyBudgetRepository(client: client)
        expenseRepo = ExpenseRepository(client: client)
        subCategoryRepo = SubCategoryRepository(client: client)
        saveInsteadRepo = SaveInsteadRepository(client: client)
    }

    /// Reloads the month on screen.
    func loadData() async {
        await loadData(for: currentMonth)
    }

    func loadData(for month: Date) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let month = Month.start(of: month)
        currentMonth = month

        do {
            // Independent fetches, run in parallel.
            async let expensesTask = expenseRepo.getAllExpenses()
            async let subCategoriesTask = subCategoryRepo.getAllSubCategory()
            async let budgetTask = budgetRepo.getForMonth(month)
            async let savedTask = saveInsteadRepo.getAllSaveInstead()

            let expenses = try await expensesTask
            let subCategories = try await subCategoriesTask
            let budget = try await budgetTask
            let saved = try await savedTask

            // The user may have switched month while this was loading.
            guard Month.isSame(month, currentMonth) else { return }

            monthlyBudget = budget
            savedThisMonth = expenseSummary.totalSaved(saved, in: month)
            self.subCategories = Dictionary(uniqueKeysWithValues: subCategories.map { ($0.id, $0) })
            recentExpenses = Array(expenseSummary.expenses(expenses, in: month).prefix(2))
            totalSpent = expenseSummary.totalSpent(expenses, in: month)
            needsSpent = expenseSummary.spent(expenses, subCategories: subCategories, kind: .need, in: month)
            wantsSpent = expenseSummary.spent(expenses, subCategories: subCategories, kind: .want, in: month)

            needsRemaining = Double(budget?.needs_amount ?? 0) - needsSpent
            wantsRemaining = Double(budget?.wants_amount ?? 0) - wantsSpent
            hasLoaded = true
            loadedMonth = month
        } catch {
            errorMessage = error.localizedDescription
            print("Error loading plan data: \(error)")
        }
    }
}
