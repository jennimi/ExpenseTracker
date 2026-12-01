//
//  MonthlyBudgetRepository.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 22/10/26.
//

import Foundation

struct MonthlyBudgetRepository {
    private let tab = "monthly_budget"
    private let client: SheetsClient

    init(client: SheetsClient = .shared) {
        self.client = client
    }

    func insertMonthlyBudget(_ monthlyBudget: MonthlyBudget) async throws {
        try validate(monthlyBudget)
        if try await getForMonth(monthlyBudget.month) != nil {
            throw SheetsError.invalid("A budget for this month already exists.")
        }
        try await client.insert(tab, monthlyBudget)
    }

    /// Newest month first.
    func getAllMonthlyBudget() async throws -> [MonthlyBudget] {
        let budgets: [MonthlyBudget] = try await client.list(tab)
        return budgets.sorted { $0.month > $1.month }
    }

    func getMonthlyBudget(id: UUID) async throws -> MonthlyBudget {
        let budgets = try await getAllMonthlyBudget()
        guard let budget = budgets.first(where: { $0.id == id }) else {
            throw SheetsError.notFound
        }
        return budget
    }

    /// Returns nil when the month has no budget yet. That is a normal state, not an error.
    func getForMonth(_ month: Date) async throws -> MonthlyBudget? {
        let budgets = try await getAllMonthlyBudget()
        return budgets.first {
            Calendar.current.isDate($0.month, equalTo: month, toGranularity: .month)
        }
    }

    func updateMonthlyBudget(_ monthlyBudget: MonthlyBudget) async throws {
        try validate(monthlyBudget)
        try await client.update(tab, id: monthlyBudget.id, monthlyBudget)
    }

    func deleteMonthlyBudget(id: UUID) async throws {
        try await client.delete(tab, id: id)
    }

    private func validate(_ budget: MonthlyBudget) throws {
        guard budget.total_amount >= 0, budget.needs_amount >= 0, budget.wants_amount >= 0 else {
            throw SheetsError.invalid("Budget amounts must be zero or more.")
        }
    }
}
