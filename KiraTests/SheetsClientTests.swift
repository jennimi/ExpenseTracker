//
//  SheetsClientTests.swift
//  KiraTests
//
//  SheetsClient against FakeSheetsServer: setup, CRUD, the stored cell format, and errors.
//

import Foundation
import Testing
@testable import Kira

@Suite("Sheets client")
struct SheetsClientTests {

    // MARK: - Bootstrap

    @Test func bootstrapCreatesEveryTabWithHeadersAndSeedData() async throws {
        let (server, _) = try await makeSheet()

        #expect(server.tabTitles == SheetsSchema.tabOrder)
        for tab in SheetsSchema.tabOrder {
            let header = server.rows(of: tab).first as? [String]
            #expect(header == (try SheetsSchema.headers(for: tab)))
        }
        #expect(server.rows(of: "sub_category").count == 1 + 10)
        #expect(server.rows(of: "monthly_budget").count == 1 + 1)
        #expect(server.rows(of: "expense").count == 1)
    }

    @Test func bootstrapTwiceDoesNotSeedAgain() async throws {
        let (server, client) = try await makeSheet()
        try await client.bootstrap()

        #expect(server.rows(of: "sub_category").count == 1 + 10)
        #expect(server.rows(of: "monthly_budget").count == 1 + 1)
    }

    @Test func seededBudgetIsForThisMonthAndSpendableOnly() async throws {
        let (_, client) = try await makeSheet()
        let budget = try #require(try await MonthlyBudgetRepository(client: client).getForMonth(Date()))

        #expect(budget.total_amount == budget.needs_amount + budget.wants_amount)
        #expect(Month.isSame(budget.month, Date()))
    }

    @Test func bootstrapAddsNewColumnsWithoutTouchingData() async throws {
        let (server, client) = try await makeSheet(bootstrapped: false)
        let oldHeader = ["id", "title", "amount", "date", "subcategory_id", "created_at"]
        let row: [Any] = [UUID().uuidString.lowercased(), "Sneakers", 900_000, "2026-11-02",
                          UUID().uuidString.lowercased(), "2026-11-02T10:00:00.000Z"]
        server.addTab("save_instead", rows: [oldHeader, row])

        try await client.bootstrap()

        let rows = server.rows(of: "save_instead")
        #expect(rows.first as? [String] == oldHeader + ["note"])
        #expect(rows[1][1] as? String == "Sneakers")
        let items = try await SaveInsteadRepository(client: client).getAllSaveInstead()
        #expect(items.count == 1)
        #expect(items.first?.note == nil)
        // The tab already existed, so no starter data is added to it; others are created.
        #expect(server.tabTitles.sorted() == SheetsSchema.tabOrder.sorted())
    }

    @Test func bootstrapLeavesUnknownHeaderLayoutsAlone() async throws {
        let (server, client) = try await makeSheet(bootstrapped: false)
        server.addTab("expense", rows: [["custom", "layout"]])

        try await client.bootstrap()

        #expect(server.rows(of: "expense").first as? [String] == ["custom", "layout"])
    }

    // MARK: - CRUD

    @Test func insertedExpenseReadsBackIdentical() async throws {
        let (_, client) = try await makeSheet()
        let repo = ExpenseRepository(client: client)
        let created = Date(timeIntervalSince1970: 1_790_000_000.123)
        let expense = makeExpense("Coffee", amount: 32_000, on: date(2026, 11, 30),
                                  note: nil, createdAt: created)

        try await repo.insertExpense(expense)
        let loaded = try await repo.getExpense(id: expense.id)

        #expect(loaded.title == "Coffee")
        #expect(loaded.amount == 32_000)
        #expect(loaded.note == nil)
        #expect(loaded.icon == nil)
        #expect(Calendar.current.isDate(loaded.date, inSameDayAs: date(2026, 11, 30)))
        #expect(abs(loaded.created_at.timeIntervalSince(created)) < 0.001)
    }

    @Test func cellsAreStoredAsReadableTextAndNumbers() async throws {
        let (server, client) = try await makeSheet()
        let expense = makeExpense("Coffee", amount: 32_000, on: date(2026, 11, 30), note: "oat milk")
        try await ExpenseRepository(client: client).insertExpense(expense)

        let row = try #require(server.rows(of: "expense").last)
        #expect(row[0] as? String == expense.id.uuidString)
        #expect((row[2] as? NSNumber)?.intValue == 32_000)
        #expect(row[3] as? String == "2026-11-30")
        #expect(row[6] as? String == "oat milk")
        let createdAt = try #require(row[7] as? String)
        #expect(createdAt.contains("T") && createdAt.hasSuffix("Z"))
    }

    @Test func updateChangesOnlyThatRow() async throws {
        let (server, client) = try await makeSheet()
        let repo = ExpenseRepository(client: client)
        let first = makeExpense("First")
        let second = makeExpense("Second")
        try await repo.insertExpense(first)
        try await repo.insertExpense(second)

        let edited = Expense(id: first.id, title: "First, edited", amount: 99_000, date: first.date,
                             subcategory_id: first.subcategory_id, icon: nil, note: "changed",
                             created_at: first.created_at)
        try await repo.updateExpense(edited)

        #expect(try await repo.getExpense(id: first.id).title == "First, edited")
        #expect(try await repo.getExpense(id: first.id).note == "changed")
        #expect(try await repo.getExpense(id: second.id).title == "Second")
        #expect(server.rows(of: "expense").count == 3)
    }

    @Test func deleteRemovesTheRightRow() async throws {
        let (server, client) = try await makeSheet()
        let repo = ExpenseRepository(client: client)
        let items = (1...3).map { makeExpense("Item \($0)") }
        for item in items { try await repo.insertExpense(item) }

        try await repo.deleteExpense(id: items[1].id)

        let titles = try await repo.getAllExpenses().map(\.title).sorted()
        #expect(titles == ["Item 1", "Item 3"])
        #expect(server.rows(of: "expense").count == 3)
    }

    @Test func missingRecordsAreReportedAsNotFound() async throws {
        let (_, client) = try await makeSheet()
        let repo = ExpenseRepository(client: client)

        await #expect(throws: SheetsError.self) { try await repo.deleteExpense(id: UUID()) }
        await #expect(throws: SheetsError.self) { try await repo.updateExpense(makeExpense()) }
        await #expect(throws: SheetsError.self) { try await repo.getExpense(id: UUID()) }
    }

    @Test func blankRowsInTheSheetAreSkipped() async throws {
        let (server, client) = try await makeSheet(bootstrapped: false)
        let header = try SheetsSchema.headers(for: "expense")
        let id = UUID()
        server.addTab("expense", rows: [header, [], [id.uuidString, "Kept", 10_000, "2026-11-01", UUID().uuidString, "", "", "2026-11-01T01:00:00Z"]])

        let expenses = try await ExpenseRepository(client: client).getAllExpenses()

        #expect(expenses.map(\.id) == [id])
        #expect(expenses.first?.icon == nil)
    }

    // MARK: - Errors and auth

    @Test func expiredTokenIsRefreshedAndTheRequestRetried() async throws {
        let (server, client) = try await makeSheet()
        server.failNextRequest(status: 401)

        let subCategories = try await SubCategoryRepository(client: client).getAllSubCategory()

        #expect(subCategories.count == 10)
        let reads = server.requestLog.filter { $0.hasPrefix("GET /values/sub_category") }
        #expect(reads.count == 2)
    }

    @Test func noAccessExplainsHowToShareTheSheet() async throws {
        let (server, client) = try await makeSheet()
        server.failNextRequest(status: 403)

        do {
            _ = try await ExpenseRepository(client: client).getAllExpenses()
            Issue.record("Expected an error")
        } catch {
            #expect(error.localizedDescription.contains("Share it with"))
        }
    }

    @Test func unconfiguredClientRefusesToCallGoogle() async throws {
        var client = SheetsClient()
        client.isConfigured = false

        do {
            _ = try await ExpenseRepository(client: client).getAllExpenses()
            Issue.record("Expected an error")
        } catch {
            #expect(error.localizedDescription.contains("not configured"))
        }
    }
}
