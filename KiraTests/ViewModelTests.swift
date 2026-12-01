//
//  ViewModelTests.swift
//  KiraTests
//
//  Each screen's view model against a sheet holding the demo data.
//

import Foundation
import Testing
@testable import Kira

@Suite("View models")
struct ViewModelTests {

    // MARK: - Plan

    @Test func planShowsThisMonthsBalance() async throws {
        let (_, client) = try await makeDemoSheet()
        let plan = PlanViewModel(client: client)

        await plan.loadData()

        #expect(plan.errorMessage == nil)
        #expect(plan.monthlyBudget?.total_amount == 4_640_000)
        #expect(plan.totalSpent == 800_000)
        #expect(plan.totalRemaining == 3_840_000)
        #expect(plan.needsRemaining == 2_900_000 - 595_000)
        #expect(plan.wantsRemaining == 1_740_000 - 205_000)
        #expect(plan.savedThisMonth == 900_000)   // not part of spending
        #expect(plan.recentExpenses.count == 2)
    }

    @Test func planForAMonthWithoutBudgetOrExpenses() async throws {
        let (_, client) = try await makeDemoSheet()
        let plan = PlanViewModel(client: client)

        await plan.loadData(for: Month.adding(-2, to: Date()))

        #expect(plan.hasLoaded)
        #expect(plan.monthlyBudget == nil)
        #expect(plan.totalSpent == 0)
        #expect(plan.recentExpenses.isEmpty)
    }

    @Test func planGoesNegativeWhenOverBudget() async throws {
        let (_, client) = try await makeDemoSheet()
        let wantsID = try await subCategory("Shopping", .want, in: client).id
        try await ExpenseRepository(client: client).insertExpense(makeExpense("Laptop", amount: 2_000_000, subcategory: wantsID))
        let plan = PlanViewModel(client: client)

        await plan.loadData()

        #expect(plan.wantsRemaining == 1_740_000 - 2_205_000)
        #expect(plan.wantsRemaining < 0)
    }

    // MARK: - Add / edit

    @Test func addingAnExpenseSavesItAndUpdatesThePlan() async throws {
        let (_, client) = try await makeDemoSheet()
        let form = AddExpenseViewModel(client: client)
        await form.loadSubcategories()
        form.title = "  Coffee  "
        form.amount = 25_000
        form.note = "\n"

        #expect(form.isValid)
        #expect(await form.save())

        let saved = try #require(try await ExpenseRepository(client: client).getAllExpenses().first { $0.title == "Coffee" })
        #expect(saved.note == nil)
        let plan = PlanViewModel(client: client)
        await plan.loadData()
        #expect(plan.totalRemaining == 3_815_000)
    }

    @Test func formIsInvalidUntilTitleAmountAndCategoryAreSet() async throws {
        let (_, client) = try await makeDemoSheet()
        let form = AddExpenseViewModel(client: client)
        #expect(!form.isValid)
        form.title = "Taxi"
        form.amount = 0
        #expect(!form.isValid)
        form.amount = 10_000
        #expect(!form.isValid)   // no subcategory loaded yet
        await form.loadSubcategories()
        #expect(form.isValid)
        #expect(form.selectedCategoryKind == .need)
    }

    @Test func editingKeepsTheSameRowAndCreationTime() async throws {
        let (_, client) = try await makeDemoSheet()
        let repo = ExpenseRepository(client: client)
        let original = try #require(try await repo.getAllExpenses().first { $0.title == "Movie night" })

        let form = AddExpenseViewModel(editing: .expense(original), client: client)
        await form.loadSubcategories()
        #expect(form.isEditing)
        #expect(form.selectedCategoryKind == .want)   // jumps to the entry's side
        #expect(form.selectedSubcategoryId == original.subcategory_id)
        form.amount = 150_000
        #expect(await form.save())

        let updated = try await repo.getExpense(id: original.id)
        #expect(updated.amount == 150_000)
        #expect(updated.created_at == original.created_at)
        #expect(try await repo.getAllExpenses().count == 5)
    }

    @Test func switchingToSavedInsteadMovesTheEntry() async throws {
        let (_, client) = try await makeDemoSheet()
        let expenses = ExpenseRepository(client: client)
        let original = try #require(try await expenses.getAllExpenses().first { $0.title == "Movie night" })

        let form = AddExpenseViewModel(editing: .expense(original), client: client)
        await form.loadSubcategories()
        form.isSavedInstead = true
        #expect(await form.save())

        #expect(try await expenses.getAllExpenses().contains { $0.id == original.id } == false)
        let saved = try await SaveInsteadRepository(client: client).getSaveInstead(id: original.id)
        #expect(saved.title == "Movie night")
        let plan = PlanViewModel(client: client)
        await plan.loadData()
        #expect(plan.savedThisMonth == 900_000 + 120_000)
        #expect(plan.totalSpent == 800_000 - 120_000)
    }

    @Test func deletingFromTheForm() async throws {
        let (_, client) = try await makeDemoSheet()
        let saved = try #require(try await SaveInsteadRepository(client: client).getAllSaveInstead().first)

        let form = AddExpenseViewModel(editing: .savedInstead(saved), client: client)
        #expect(await form.deleteOriginal())

        #expect(try await SaveInsteadRepository(client: client).getAllSaveInstead().isEmpty)
    }

    @Test func aFailedSaveKeepsTheFormOpenWithAnError() async throws {
        let (server, client) = try await makeDemoSheet()
        let form = AddExpenseViewModel(client: client)
        await form.loadSubcategories()
        form.title = "Coffee"
        form.amount = 25_000

        server.failNextRequest(status: 500, message: "Backend error")
        #expect(await form.save() == false)
        #expect(form.showError)
        #expect(form.errorMessage.contains("Backend error"))
    }

    // MARK: - Budget editor

    @Test func editingThisMonthsBudget() async throws {
        let (_, client) = try await makeDemoSheet()
        let editor = BudgetEditorViewModel(month: Date(), client: client)
        await editor.load()

        #expect(editor.existing != nil)
        #expect(editor.copiedFrom == nil)
        #expect(editor.needs == 2_900_000)
        editor.wants = 1_000_000
        #expect(editor.total == 3_900_000)
        #expect(await editor.save())

        let budget = try #require(try await MonthlyBudgetRepository(client: client).getForMonth(Date()))
        #expect(budget.total_amount == 3_900_000)
        #expect(try await MonthlyBudgetRepository(client: client).getAllMonthlyBudget().count == 2)
    }

    @Test func aNewMonthStartsFromTheLatestEarlierBudget() async throws {
        let (_, client) = try await makeDemoSheet()
        let next = Month.adding(1, to: Date())
        let editor = BudgetEditorViewModel(month: next, client: client)
        await editor.load()

        #expect(editor.existing == nil)
        #expect(editor.copiedFrom.map { Month.isSame($0, Date()) } == true)
        #expect(editor.total == 4_640_000)
        #expect(await editor.save())

        let saved = try await MonthlyBudgetRepository(client: client).getForMonth(next)
        #expect(saved?.needs_amount == 2_900_000)
        #expect(saved.map { Month.start(of: $0.month) == $0.month } == true)
    }

    @Test func aMonthBeforeAnyBudgetStartsEmpty() async throws {
        let (_, client) = try await makeDemoSheet()
        let editor = BudgetEditorViewModel(month: Month.adding(-6, to: Date()), client: client)
        await editor.load()

        #expect(editor.needs == nil)
        #expect(editor.copiedFrom == nil)
        #expect(!editor.isValid)
        editor.needs = 0
        editor.wants = 0
        #expect(!editor.isValid)   // a zero budget is almost certainly a typo
        editor.needs = 1
        #expect(editor.isValid)
    }

    // MARK: - List

    @Test func listFiltersByKind() async throws {
        let (_, client) = try await makeDemoSheet()
        let list = ExpenseListViewModel(month: Date(), filter: .all, client: client)
        await list.load()

        #expect(list.entries.count == 5)
        #expect(list.total == 800_000)
        list.filter = .needs
        #expect(list.total == 595_000)
        list.filter = .wants
        #expect(list.total == 205_000)
        list.filter = .savedInstead
        #expect(list.entries.map(\.title) == ["Sneakers"])
        #expect(list.days.flatMap(\.entries).count == 1)
    }

    @Test func listGroupsByDayNewestFirst() async throws {
        let (_, client) = try await makeDemoSheet()
        let list = ExpenseListViewModel(month: Date(), filter: .all, client: client)
        await list.load()

        let days = list.days.map(\.day)
        #expect(days == days.sorted(by: >))
        #expect(list.days.flatMap(\.entries).count == 5)
    }

    @Test func deletingFromTheList() async throws {
        let (_, client) = try await makeDemoSheet()
        let list = ExpenseListViewModel(month: Date(), filter: .all, client: client)
        await list.load()
        let movie = try #require(list.entries.first { $0.title == "Movie night" })

        #expect(await list.delete(movie))

        #expect(list.total == 680_000)
        #expect(try await ExpenseRepository(client: client).getAllExpenses().count == 4)
    }

    // MARK: - Insights

    @Test func insightsSplitAndBreakdown() async throws {
        let (_, client) = try await makeDemoSheet()
        let insights = InsightsViewModel(client: client)
        await insights.load()

        #expect(insights.totalSpent == 800_000)
        #expect(insights.needsSpent == 595_000)
        #expect(insights.wantsSpent == 205_000)
        #expect(insights.breakdown.first?.name == "Groceries")
        #expect(insights.breakdown.count == 5)
        #expect(insights.savedThisMonth == 900_000)
        #expect(insights.budgetUsed.map { abs($0 - 800_000.0 / 4_640_000.0) < 0.0001 } == true)

        insights.show(Month.adding(-1, to: Date()))
        #expect(insights.totalSpent == 0)
        #expect(insights.budget?.total_amount == 4_000_000)
    }
}
