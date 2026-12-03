//
//  OfflineTests.swift
//  KiraTests
//
//  Working without a connection: reads come from the copy on the phone, changes queue up,
//  and they reach the sheet in order once the connection is back.
//

import Foundation
import Testing
@testable import Kira

/// Demo data in a sheet whose client has an in-memory offline store, loaded once while online.
private func makeOfflineReadySheet(store: OfflineStore = OfflineStore(fileURL: nil)) async throws -> (server: FakeSheetsServer, client: SheetsClient, store: OfflineStore) {
    let server = FakeSheetsServer()
    let client = server.makeClient(store: store)
    try await DemoMode.seedSampleData(client: client)
    // Reading every tab once fills the cache, as opening the app would.
    await PlanViewModel(client: client).loadData()
    return (server, client, store)
}

@Suite("Offline")
struct OfflineTests {

    @Test func readsComeFromTheCacheWhenOffline() async throws {
        let (server, client, store) = try await makeOfflineReadySheet()
        server.isOffline = true
        let plan = PlanViewModel(client: client)

        await plan.loadData()

        #expect(plan.errorMessage == nil)
        #expect(plan.totalSpent == 800_000)
        #expect(plan.monthlyBudget?.total_amount == 4_640_000)
        #expect(store.isOffline)
    }

    @Test func addingOfflineQueuesItAndShowsItRightAway() async throws {
        let (server, client, store) = try await makeOfflineReadySheet()
        let groceries = try await subCategory("Groceries", .need, in: client)
        server.isOffline = true

        try await ExpenseRepository(client: client).insertExpense(makeExpense("Coffee", amount: 25_000, subcategory: groceries.id))

        #expect(store.pendingCount == 1)
        #expect(server.rows(of: "expense").count == 6)   // header + 5: not sent yet
        let plan = PlanViewModel(client: client)
        await plan.loadData()
        #expect(plan.totalSpent == 825_000)
    }

    @Test func queuedChangesSyncInOrderWhenBackOnline() async throws {
        let (server, client, store) = try await makeOfflineReadySheet()
        let repo = ExpenseRepository(client: client)
        let groceries = try await subCategory("Groceries", .need, in: client)
        let existing = try await repo.getAllExpenses().first { $0.title == "Movie night" }!
        server.isOffline = true

        // Add, then edit that same new entry, then delete an old one: order matters.
        let coffee = makeExpense("Coffee", amount: 25_000, subcategory: groceries.id)
        try await repo.insertExpense(coffee)
        try await repo.updateExpense(Expense(id: coffee.id, title: "Iced coffee", amount: 30_000, date: coffee.date,
                                             subcategory_id: coffee.subcategory_id, icon: nil, note: nil, created_at: coffee.created_at))
        try await repo.deleteExpense(id: existing.id)
        #expect(store.pendingCount == 3)
        #expect(store.pendingRowIDs == [coffee.id])

        server.isOffline = false
        await client.syncPending()

        #expect(store.pendingCount == 0)
        #expect(!store.isOffline)
        #expect(store.lastSyncedAt != nil)
        let synced = try await ExpenseRepository(client: server.makeClient()).getAllExpenses()   // straight from the sheet
        #expect(synced.contains { $0.id == coffee.id && $0.title == "Iced coffee" && $0.amount == 30_000 })
        #expect(!synced.contains { $0.id == existing.id })
        #expect(synced.count == 5)
    }

    @Test func syncStopsAndKeepsChangesWhileStillOffline() async throws {
        let (server, client, store) = try await makeOfflineReadySheet()
        let groceries = try await subCategory("Groceries", .need, in: client)
        server.isOffline = true
        try await ExpenseRepository(client: client).insertExpense(makeExpense(subcategory: groceries.id))
        let generation = store.syncGeneration

        await client.syncPending()

        #expect(store.pendingCount == 1)
        #expect(store.syncGeneration == generation)
    }

    @Test func aChangeWaitsBehindOlderQueuedOnesEvenOnline() async throws {
        let (server, client, store) = try await makeOfflineReadySheet()
        let groceries = try await subCategory("Groceries", .need, in: client)
        server.isOffline = true
        let first = makeExpense("First", subcategory: groceries.id)
        try await ExpenseRepository(client: client).insertExpense(first)
        server.isOffline = false

        let second = makeExpense("Second", subcategory: groceries.id)
        try await ExpenseRepository(client: client).insertExpense(second)

        // Sending the queue first means both are in, first before second.
        #expect(store.pendingCount == 0)
        let titles = server.rows(of: "expense").compactMap { $0[1] as? String }
        #expect(titles.suffix(2) == ["First", "Second"])
    }

    @Test func savingIsStillValidatedOffline() async throws {
        let (server, client, store) = try await makeOfflineReadySheet()
        server.isOffline = true

        await #expect(throws: SheetsError.self) {
            try await ExpenseRepository(client: client).insertExpense(makeExpense(amount: 0))
        }
        #expect(store.pendingCount == 0)
    }

    @Test func newSubcategoryOfflineCanBeUsedStraightAway() async throws {
        let (server, client, store) = try await makeOfflineReadySheet()
        server.isOffline = true
        let editor = SubCategoryEditorViewModel(kind: .want, client: client)
        editor.name = "Coffee"
        editor.icon = "cup.and.saucer.fill"

        let created = try #require(await editor.save())
        try await ExpenseRepository(client: client).insertExpense(makeExpense(subcategory: created.id))

        let form = AddExpenseViewModel(client: client)
        await form.loadSubcategories()
        form.selectedCategoryKind = .want
        #expect(form.subcategories.contains { $0.name == "Coffee" })
        #expect(store.pendingCount == 2)

        server.isOffline = false
        await client.syncPending()
        #expect(try await subCategory("Coffee", .want, in: server.makeClient()).id == created.id)
    }

    @Test func launchingOfflineWorksAfterTheFirstOnlineLaunch() async throws {
        let (server, client, _) = try await makeOfflineReadySheet()
        server.isOffline = true
        try await client.bootstrap()   // no throw: it was set up before

        let fresh = FakeSheetsServer()
        fresh.isOffline = true
        let freshClient = fresh.makeClient(store: OfflineStore(fileURL: nil))
        await #expect(throws: SheetsError.self) { try await freshClient.bootstrap() }
    }

    @Test func noCacheYetGivesAClearOfflineError() async throws {
        let server = FakeSheetsServer()
        try await server.makeClient().bootstrap()
        server.isOffline = true
        let plan = PlanViewModel(client: server.makeClient(store: OfflineStore(fileURL: nil)))

        await plan.loadData()

        #expect(plan.errorMessage == SheetsError.offline.localizedDescription)
    }

    @Test func outboxAndCacheSurviveARestart() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("kira-offline-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let (server, client, _) = try await makeOfflineReadySheet(store: OfflineStore(fileURL: file))
        let groceries = try await subCategory("Groceries", .need, in: client)
        server.isOffline = true
        try await ExpenseRepository(client: client).insertExpense(makeExpense("Coffee", amount: 25_000, subcategory: groceries.id))

        // The app is closed and opened again, still offline.
        let reopened = OfflineStore(fileURL: file)
        let reopenedClient = server.makeClient(store: reopened)
        #expect(reopened.pendingCount == 1)
        #expect(reopened.isBootstrapped)
        let plan = PlanViewModel(client: reopenedClient)
        await plan.loadData()
        #expect(plan.totalSpent == 825_000)

        server.isOffline = false
        await reopenedClient.syncPending()
        #expect(reopened.pendingCount == 0)
        #expect(server.rows(of: "expense").count == 7)
    }

    @Test func aChangeTheSheetRejectsIsDroppedWithAMessage() async throws {
        let (server, client, store) = try await makeOfflineReadySheet()
        let groceries = try await subCategory("Groceries", .need, in: client)
        server.isOffline = true
        try await ExpenseRepository(client: client).insertExpense(makeExpense(subcategory: groceries.id))

        server.isOffline = false
        server.failNextRequest(status: 400, message: "Bad row")
        await client.syncPending()

        #expect(store.pendingCount == 0)
        #expect(store.lastError?.contains("Bad row") == true)
    }

    @Test func aBusyServerKeepsTheChangeForLater() async throws {
        let (server, client, store) = try await makeOfflineReadySheet()
        let groceries = try await subCategory("Groceries", .need, in: client)
        server.isOffline = true
        try await ExpenseRepository(client: client).insertExpense(makeExpense(subcategory: groceries.id))

        server.isOffline = false
        server.failNextRequest(status: 503, message: "Try later")
        await client.syncPending()
        #expect(store.pendingCount == 1)

        await client.syncPending()
        #expect(store.pendingCount == 0)
    }

    @Test func cellsRoundTripThroughJSON() throws {
        let cells: [SheetCell] = [SheetCell("abc"), SheetCell(350_000), SheetCell(1.5), SheetCell("")]
        let decoded = try JSONDecoder().decode([SheetCell].self, from: JSONEncoder().encode(cells))
        #expect(decoded == cells)
        #expect(decoded[1].value as? Int == 350_000)
        #expect(decoded[2].value as? Double == 1.5)
    }
}
