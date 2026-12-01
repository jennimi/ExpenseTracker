//
//  ExpenseRepository.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 22/10/26.
//

import Foundation

struct ExpenseRepository {
    private let tab = "expense"
    private let client: SheetsClient

    init(client: SheetsClient = .shared) {
        self.client = client
    }

    func insertExpense(_ expense: Expense) async throws {
        try validate(expense)
        try await client.insert(tab, expense)
    }

    /// Newest first.
    func getAllExpenses() async throws -> [Expense] {
        let expenses: [Expense] = try await client.list(tab)
        return expenses.sorted {
            ($0.date, $0.created_at) > ($1.date, $1.created_at)
        }
    }

    func getExpense(id: UUID) async throws -> Expense {
        let expenses = try await getAllExpenses()
        guard let expense = expenses.first(where: { $0.id == id }) else {
            throw SheetsError.notFound
        }
        return expense
    }

    func getRecentExpenses(limit: Int = 2) async throws -> [Expense] {
        Array(try await getAllExpenses().prefix(limit))
    }

    func updateExpense(_ expense: Expense) async throws {
        try validate(expense)
        try await client.update(tab, id: expense.id, expense)
    }

    func deleteExpense(id: UUID) async throws {
        try await client.delete(tab, id: id)
    }

    // Replaces the old database constraints.
    private func validate(_ expense: Expense) throws {
        let title = expense.title.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty, title.count <= 100 else {
            throw SheetsError.invalid("Title must be 1 to 100 characters.")
        }
        guard expense.amount > 0 else {
            throw SheetsError.invalid("Amount must be above zero.")
        }
    }
}
