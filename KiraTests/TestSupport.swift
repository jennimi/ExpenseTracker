//
//  TestSupport.swift
//  KiraTests
//

import Foundation
@testable import Kira

/// A fresh in-memory spreadsheet per test, so tests can run in parallel.
func makeSheet(bootstrapped: Bool = true) async throws -> (server: FakeSheetsServer, client: SheetsClient) {
    let server = FakeSheetsServer()
    let client = server.makeClient()
    if bootstrapped { try await client.bootstrap() }
    return (server, client)
}

/// A fresh sheet with the same sample data demo mode uses.
/// This month: Needs 595.000, Wants 205.000, Saved Instead 900.000; budget 2.900.000 + 1.740.000.
func makeDemoSheet() async throws -> (server: FakeSheetsServer, client: SheetsClient) {
    let (server, client) = try await makeSheet(bootstrapped: false)
    try await DemoMode.seedSampleData(client: client)
    return (server, client)
}

func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    Calendar.current.date(from: DateComponents(year: year, month: month, day: day))!
}

func makeExpense(
    _ title: String = "Lunch",
    amount: Int = 50_000,
    on day: Date = Date(),
    subcategory: UUID = UUID(),
    note: String? = nil,
    createdAt: Date = Date()
) -> Expense {
    Expense(id: UUID(), title: title, amount: amount, date: day, subcategory_id: subcategory,
            icon: nil, note: note, created_at: createdAt)
}

func subCategory(_ name: String, _ kind: CategoryKind, in client: SheetsClient) async throws -> SubCategory {
    try await SubCategoryRepository(client: client).getAllSubCategory()
        .first { $0.name == name && $0.kind == kind }!
}
