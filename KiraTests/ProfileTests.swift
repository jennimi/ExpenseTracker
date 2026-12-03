//
//  ProfileTests.swift
//  KiraTests
//
//  Editing and deleting subcategories, Profile stats, CSV export and history search.
//

import Foundation
import Testing
@testable import Kira

@Suite("Subcategories and profile")
struct ProfileTests {

    // MARK: - Editing subcategories

    @Test func renamingASubcategoryKeepsItsEntries() async throws {
        let (_, client) = try await makeDemoSheet()
        let groceries = try await subCategory("Groceries", .need, in: client)
        let editor = SubCategoryEditorViewModel(editing: groceries, client: client)
        editor.name = "Supermarket"

        let saved = await editor.save()

        #expect(saved?.id == groceries.id)
        let all = try await SubCategoryRepository(client: client).getAllSubCategory()
        #expect(all.contains { $0.id == groceries.id && $0.name == "Supermarket" })
        #expect(!all.contains { $0.name == "Groceries" })
    }

    @Test func movingASubcategoryToWantsMovesItsSpending() async throws {
        let (_, client) = try await makeDemoSheet()
        let groceries = try await subCategory("Groceries", .need, in: client)
        let editor = SubCategoryEditorViewModel(editing: groceries, client: client)
        editor.kind = .want
        #expect(editor.changesKind)

        _ = await editor.save()
        let plan = PlanViewModel(client: client)
        await plan.loadData()

        #expect(plan.needsSpent == 595_000 - 350_000)
        #expect(plan.wantsSpent == 205_000 + 350_000)
    }

    @Test func renamingToAnExistingNameFails() async throws {
        let (_, client) = try await makeDemoSheet()
        let groceries = try await subCategory("Groceries", .need, in: client)
        let editor = SubCategoryEditorViewModel(editing: groceries, client: client)
        editor.name = "transport"

        #expect(await editor.save() == nil)
        #expect(editor.errorMessage?.contains("already exists") == true)
    }

    @Test func unchangedEditHasNothingToSave() async throws {
        let (_, client) = try await makeDemoSheet()
        let editor = SubCategoryEditorViewModel(editing: try await subCategory("Groceries", .need, in: client), client: client)
        #expect(!editor.hasChanges)
        editor.icon = "basket.fill"
        #expect(editor.hasChanges)
    }

    // MARK: - Deleting subcategories

    @Test func usageCountsExpensesAndSavedInstead() async throws {
        let (_, client) = try await makeDemoSheet()
        let manage = ManageSubCategoriesViewModel(client: client)
        await manage.load()

        let shopping = try await subCategory("Shopping", .want, in: client)
        let groceries = try await subCategory("Groceries", .need, in: client)
        let subscriptions = try await subCategory("Subscriptions", .want, in: client)
        #expect(manage.usageCount(of: shopping) == 1)      // the saved-instead sneakers
        #expect(manage.usageCount(of: groceries) == 1)
        #expect(manage.usageCount(of: subscriptions) == 0)
    }

    @Test func deletingAnUnusedSubcategory() async throws {
        let (_, client) = try await makeDemoSheet()
        let manage = ManageSubCategoriesViewModel(client: client)
        await manage.load()
        let subscriptions = try await subCategory("Subscriptions", .want, in: client)

        #expect(await manage.delete(subscriptions))
        #expect(!manage.subCategories.contains { $0.id == subscriptions.id })
    }

    @Test func deletingAUsedSubcategoryNeedsATarget() async throws {
        let (_, client) = try await makeDemoSheet()
        let manage = ManageSubCategoriesViewModel(client: client)
        await manage.load()
        let groceries = try await subCategory("Groceries", .need, in: client)

        #expect(await manage.delete(groceries) == false)
        #expect(manage.errorMessage != nil)
        #expect(manage.subCategories.contains { $0.id == groceries.id })
    }

    @Test func deletingAUsedSubcategoryMovesItsEntries() async throws {
        let (_, client) = try await makeDemoSheet()
        let manage = ManageSubCategoriesViewModel(client: client)
        await manage.load()
        let shopping = try await subCategory("Shopping", .want, in: client)
        let other = try await subCategory("Other", .want, in: client)

        #expect(await manage.delete(shopping, movingEntriesTo: other))

        let saved = try await SaveInsteadRepository(client: client).getAllSaveInstead()
        #expect(saved.allSatisfy { $0.subcategory_id == other.id })
        #expect(manage.usageCount(of: other) == 1)
        #expect(!manage.subCategories.contains { $0.id == shopping.id })
    }

    @Test func moveTargetsListTheSameKindFirst() async throws {
        let (_, client) = try await makeDemoSheet()
        let manage = ManageSubCategoriesViewModel(client: client)
        await manage.load()
        let groceries = try await subCategory("Groceries", .need, in: client)

        let targets = manage.moveTargets(for: groceries)

        #expect(!targets.contains { $0.id == groceries.id })
        #expect(targets.prefix(4).allSatisfy { $0.kind == .need })
        #expect(targets.last?.kind == .want)
    }

    @Test func editingFromTheAddExpenseGridUpdatesTheSelection() async throws {
        let (_, client) = try await makeDemoSheet()
        let form = AddExpenseViewModel(client: client)
        await form.loadSubcategories()
        let selected = try #require(form.subcategories.first { $0.id == form.selectedSubcategoryId })

        form.didUpdate(SubCategory(id: selected.id, kind: .want, name: "Moved", icon: selected.icon))

        #expect(form.selectedCategoryKind == .want)
        #expect(form.subcategories.contains { $0.name == "Moved" })
    }

    // MARK: - Profile stats

    @Test func profileStatsFromDemoData() async throws {
        let (_, client) = try await makeDemoSheet()
        let profile = ProfileViewModel(client: client)

        await profile.load()

        #expect(profile.errorMessage == nil)
        #expect(profile.stats.savedAllTime == 900_000)
        #expect(profile.stats.entriesLogged == 6)
        #expect(profile.stats.monthsBudgeted == 1)      // last month; this one isn't over
        #expect(profile.stats.monthsUnderBudget == 1)
        #expect(profile.stats.trackingSince == Month.adding(-1, to: Date()))
        #expect(profile.subCategoryCount == 10)
        #expect(profile.csv?.text.split(separator: "\n").count == 7)   // header + 6 entries
    }

    @Test func streakCountsConsecutiveDaysEndingTodayOrYesterday() {
        let today = date(2026, 12, 10)
        let entries = [9, 8, 7, 5].map { makeExpense(on: date(2026, 12, $0)) }

        let stats = ProfileStats(expenses: entries, saved: [], budgets: [], today: today)

        #expect(stats.streakDays == 3)   // 9, 8, 7; nothing yet today doesn't break it
        #expect(ProfileStats(expenses: entries, saved: [], budgets: [], today: date(2026, 12, 12)).streakDays == 0)
    }

    @Test func overspentMonthsDontCountAsWithinBudget() {
        let budgets = [10, 11].map { MonthlyBudget(id: UUID(), month: date(2026, $0, 1), total_amount: 1_000_000, needs_amount: 600_000, wants_amount: 400_000) }
        let expenses = [
            makeExpense(amount: 1_200_000, on: date(2026, 10, 5)),
            makeExpense(amount: 300_000, on: date(2026, 11, 5))
        ]

        let stats = ProfileStats(expenses: expenses, saved: [], budgets: budgets, today: date(2026, 12, 2))

        #expect(stats.monthsBudgeted == 2)
        #expect(stats.monthsUnderBudget == 1)
        #expect(stats.trackingSince == date(2026, 10, 1))
    }

    // MARK: - CSV

    @Test func csvEscapesCommasQuotesAndNewlines() {
        #expect(CSVExport.escape("Lunch") == "Lunch")
        #expect(CSVExport.escape("Rice, eggs") == "\"Rice, eggs\"")
        #expect(CSVExport.escape("The \"good\" one") == "\"The \"\"good\"\" one\"")
        #expect(CSVExport.escape("line\nbreak") == "\"line\nbreak\"")
    }

    @Test func csvRowsAreNewestFirstWithSubcategory() {
        let food = SubCategory(id: UUID(), kind: .want, name: "Dining Out", icon: "fork.knife")
        let older = makeExpense("Coffee", amount: 30_000, on: date(2026, 11, 1), subcategory: food.id)
        let newer = makeExpense("Dinner, late", amount: 120_000, on: date(2026, 11, 3), subcategory: food.id, note: "with Ana")

        let lines = CSVExport.make(expenses: [older, newer], saved: [], subCategories: [food])
            .split(separator: "\n").map(String.init)

        #expect(lines[0] == "Date,Type,Title,Amount,Category,Subcategory,Note")
        #expect(lines[1] == "2026-11-03,Expense,\"Dinner, late\",120000,Wants,Dining Out,with Ana")
        #expect(lines[2].hasPrefix("2026-11-01,Expense,Coffee,30000"))
    }

    // MARK: - Search and initials

    @Test func searchFiltersHistoryButNotTotals() async throws {
        let (_, client) = try await makeDemoSheet()
        let list = ExpenseListViewModel(month: Date(), filter: .all, client: client)
        await list.load()

        list.searchText = "groceries"   // matches the title and the subcategory

        #expect(list.searchResults.map(\.title) == ["Weekly groceries"])
        #expect(list.total == 800_000)

        list.searchText = "dining"      // subcategory name only
        #expect(list.searchResults.map(\.title) == ["Lunch with team"])
    }

    @Test func initials() {
        #expect(UserProfile.initials(of: "Karyna Budi Sanjaya") == "KB")
        #expect(UserProfile.initials(of: "kira") == "K")
        #expect(UserProfile.initials(of: "  ") == "")
    }
}
