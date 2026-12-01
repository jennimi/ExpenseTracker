//
//  RepositoryTests.swift
//  KiraTests
//
//  The rules the repositories enforce now that there is no database to do it.
//

import Foundation
import Testing
@testable import Kira

@Suite("Repositories")
struct RepositoryTests {

    @Test(arguments: ["", "   ", String(repeating: "a", count: 101)])
    func expenseTitleMustBe1To100Characters(title: String) async throws {
        let (server, client) = try await makeSheet()
        await #expect(throws: SheetsError.self) {
            try await ExpenseRepository(client: client).insertExpense(makeExpense(title))
        }
        #expect(server.rows(of: "expense").count == 1)
    }

    @Test(arguments: [0, -5_000])
    func expenseAmountMustBeAboveZero(amount: Int) async throws {
        let (_, client) = try await makeSheet()
        await #expect(throws: SheetsError.self) {
            try await ExpenseRepository(client: client).insertExpense(makeExpense(amount: amount))
        }
    }

    @Test func savedInsteadFollowsTheSameRules() async throws {
        let (_, client) = try await makeSheet()
        let item = SaveInstead(id: UUID(), title: " ", amount: 10, date: Date(),
                               subcategory_id: UUID(), created_at: Date(), note: nil)
        await #expect(throws: SheetsError.self) {
            try await SaveInsteadRepository(client: client).insertSaveInstead(item)
        }
    }

    @Test func expensesComeBackNewestFirst() async throws {
        let (_, client) = try await makeSheet()
        let repo = ExpenseRepository(client: client)
        let early = Date(timeIntervalSince1970: 1_000)
        let late = Date(timeIntervalSince1970: 2_000)
        try await repo.insertExpense(makeExpense("Old", on: date(2026, 11, 1)))
        try await repo.insertExpense(makeExpense("Same day, earlier", on: date(2026, 11, 20), createdAt: early))
        try await repo.insertExpense(makeExpense("Same day, later", on: date(2026, 11, 20), createdAt: late))

        let titles = try await repo.getAllExpenses().map(\.title)
        #expect(titles == ["Same day, later", "Same day, earlier", "Old"])
    }

    @Test func subCategoryNamesAreUniquePerKindIgnoringCase() async throws {
        let (_, client) = try await makeSheet()
        let repo = SubCategoryRepository(client: client)

        await #expect(throws: SheetsError.self) {
            try await repo.insertSubCategory(SubCategory(id: UUID(), kind: .need, name: " groceries ", icon: "cart"))
        }
        // The same name under the other kind is fine.
        try await repo.insertSubCategory(SubCategory(id: UUID(), kind: .want, name: "Groceries", icon: "cart"))
    }

    @Test func renamingASubCategoryToItsOwnNameIsAllowed() async throws {
        let (_, client) = try await makeSheet()
        let repo = SubCategoryRepository(client: client)
        let groceries = try await subCategory("Groceries", .need, in: client)

        try await repo.updateSubCategory(SubCategory(id: groceries.id, kind: .need, name: "Groceries", icon: "basket.fill"))

        #expect(try await repo.getSubCategory(id: groceries.id).icon == "basket.fill")
    }

    @Test func subCategoryNeedsANameAndIcon() async throws {
        let (_, client) = try await makeSheet()
        let repo = SubCategoryRepository(client: client)
        await #expect(throws: SheetsError.self) {
            try await repo.insertSubCategory(SubCategory(id: UUID(), kind: .need, name: "Rent", icon: " "))
        }
        await #expect(throws: SheetsError.self) {
            try await repo.insertSubCategory(SubCategory(id: UUID(), kind: .need, name: "", icon: "house"))
        }
    }

    @Test func oneBudgetPerMonth() async throws {
        let (_, client) = try await makeSheet()
        let repo = MonthlyBudgetRepository(client: client)
        let duplicate = MonthlyBudget(id: UUID(), month: Month.start(of: Date()),
                                      total_amount: 1, needs_amount: 1, wants_amount: 0)

        await #expect(throws: SheetsError.self) { try await repo.insertMonthlyBudget(duplicate) }
        #expect(try await repo.getForMonth(Month.adding(-3, to: Date())) == nil)
    }

    @Test func budgetAmountsCannotBeNegative() async throws {
        let (_, client) = try await makeSheet()
        let budget = MonthlyBudget(id: UUID(), month: date(2020, 1, 1),
                                   total_amount: 0, needs_amount: -1, wants_amount: 1)
        await #expect(throws: SheetsError.self) {
            try await MonthlyBudgetRepository(client: client).insertMonthlyBudget(budget)
        }
    }
}
