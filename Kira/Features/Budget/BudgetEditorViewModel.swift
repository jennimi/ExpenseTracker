//
//  BudgetEditorViewModel.swift
//  Kira
//
//  Sets one month's Needs and Wants amounts. The total is what you can spend,
//  so it is always Needs + Wants (savings are set aside before this, out of sight).
//

import Foundation

@Observable
class BudgetEditorViewModel {
    let month: Date
    var needs: Int?
    var wants: Int?

    private(set) var existing: MonthlyBudget?
    /// Set when the amounts were prefilled from an earlier month.
    private(set) var copiedFrom: Date?
    private(set) var isLoading = false
    private(set) var isSaving = false
    var errorMessage: String?

    var total: Int { (needs ?? 0) + (wants ?? 0) }

    var isValid: Bool {
        guard let needs, let wants else { return false }
        return needs >= 0 && wants >= 0 && total > 0
    }

    private let repository: MonthlyBudgetRepository

    init(month: Date, client: SheetsClient = .shared) {
        self.month = Month.start(of: month)
        repository = MonthlyBudgetRepository(client: client)
    }

    /// Loads this month's budget. If there is none, prefills from the latest earlier month.
    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let budgets = try await repository.getAllMonthlyBudget()   // newest first
            if let current = budgets.first(where: { Month.isSame($0.month, month) }) {
                existing = current
                needs = current.needs_amount
                wants = current.wants_amount
            } else if let previous = budgets.first(where: { $0.month < month }) {
                copiedFrom = previous.month
                needs = previous.needs_amount
                wants = previous.wants_amount
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Returns true when saved.
    func save() async -> Bool {
        guard isValid, let needs, let wants else { return false }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        let budget = MonthlyBudget(
            id: existing?.id ?? UUID(),
            month: month,
            total_amount: needs + wants,
            needs_amount: needs,
            wants_amount: wants
        )
        do {
            if existing != nil {
                try await repository.updateMonthlyBudget(budget)
            } else {
                try await repository.insertMonthlyBudget(budget)
            }
            existing = budget
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
