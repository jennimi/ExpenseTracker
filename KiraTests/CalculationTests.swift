//
//  CalculationTests.swift
//  KiraTests
//
//  Pure logic: totals, breakdowns, months, money formatting, date coding.
//

import Foundation
import Testing
@testable import Kira

@Suite("Calculations")
struct CalculationTests {
    let summary = ExpenseSummary()
    let food = SubCategory(id: UUID(), kind: .need, name: "Groceries", icon: "cart.fill")
    let fun = SubCategory(id: UUID(), kind: .want, name: "Dining Out", icon: "fork.knife")

    @Test func onlyTheMonthsExpensesCount() {
        let expenses = [
            makeExpense(amount: 100, on: date(2026, 10, 31), subcategory: food.id),
            makeExpense(amount: 200, on: date(2026, 11, 1), subcategory: food.id),
            makeExpense(amount: 300, on: date(2026, 11, 30), subcategory: fun.id),
            makeExpense(amount: 400, on: date(2026, 12, 1), subcategory: fun.id)
        ]
        #expect(summary.totalSpent(expenses, in: date(2026, 11, 15)) == 500)
        #expect(summary.spent(expenses, subCategories: [food, fun], kind: .need, in: date(2026, 11, 1)) == 200)
        #expect(summary.spent(expenses, subCategories: [food, fun], kind: .want, in: date(2026, 11, 1)) == 300)
    }

    @Test func savedInsteadIsCountedSeparately() {
        let items = [
            SaveInstead(id: UUID(), title: "Sneakers", amount: 900, date: date(2026, 11, 3),
                        subcategory_id: fun.id, created_at: Date(), note: nil),
            SaveInstead(id: UUID(), title: "Old", amount: 50, date: date(2026, 10, 3),
                        subcategory_id: fun.id, created_at: Date(), note: nil)
        ]
        #expect(summary.totalSaved(items, in: date(2026, 11, 1)) == 900)
    }

    @Test func breakdownIsSortedAndSharesAddUpToOne() {
        let orphan = UUID()
        let expenses = [
            makeExpense(amount: 100, on: date(2026, 11, 2), subcategory: food.id),
            makeExpense(amount: 500, on: date(2026, 11, 3), subcategory: fun.id),
            makeExpense(amount: 200, on: date(2026, 11, 4), subcategory: food.id),
            makeExpense(amount: 200, on: date(2026, 11, 5), subcategory: orphan),
            makeExpense(amount: 9_999, on: date(2026, 12, 5), subcategory: fun.id)
        ]

        let shares = summary.breakdown(expenses, subCategories: [food, fun], in: date(2026, 11, 1))

        #expect(shares.map(\.name) == ["Dining Out", "Groceries", "Uncategorised"])
        #expect(shares.map(\.amount) == [500, 300, 200])
        #expect(shares.last?.kind == nil)
        #expect(abs(shares.map(\.share).reduce(0, +) - 1) < 0.0001)
    }

    @Test func breakdownOfAnEmptyMonthIsEmpty() {
        #expect(summary.breakdown([], subCategories: [food], in: Date()).isEmpty)
    }

    @Test func monthArithmetic() {
        #expect(Month.start(of: date(2026, 11, 30)) == date(2026, 11, 1))
        #expect(Month.adding(1, to: date(2026, 12, 31)) == date(2027, 1, 1))
        #expect(Month.adding(-1, to: date(2026, 3, 31)) == date(2026, 2, 1))
        #expect(Month.isSame(date(2026, 11, 1), date(2026, 11, 30)))
        #expect(!Month.isSame(date(2026, 11, 1), date(2025, 11, 1)))
    }

    @Test func rupiahFormatting() {
        #expect(Money.rupiah(2_900_000) == "Rp 2.900.000")
        #expect(Money.rupiah(0) == "Rp 0")
        #expect(Money.rupiah(-120_000) == "-Rp 120.000")
        #expect(Money.rupiah(1_499.6) == "Rp 1.500")
    }

    @Test func plainDatesSurviveTheRoundTrip() throws {
        struct Row: Codable { let date: Date; let created_at: Date }
        let original = Row(date: date(2026, 1, 31), created_at: Date(timeIntervalSince1970: 1_800_000_000.5))

        let data = try SheetsCoding.makeEncoder().encode(original)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["date"] as? String == "2026-01-31")

        let decoded = try SheetsCoding.makeDecoder().decode(Row.self, from: data)
        #expect(decoded.date == original.date)
        #expect(abs(decoded.created_at.timeIntervalSince(original.created_at)) < 0.001)
    }

    @Test func timestampsDoNotDriftWhenSavedAgain() throws {
        struct Row: Codable { let created_at: Date }
        for offset in 0..<200 {
            let first = try SheetsCoding.makeEncoder().encode(Row(created_at: Date(timeIntervalSince1970: 1_790_000_000 + Double(offset) / 1000)))
            let reread = try SheetsCoding.makeDecoder().decode(Row.self, from: first)
            let second = try SheetsCoding.makeEncoder().encode(reread)
            #expect(first == second)
        }
    }

    @Test func unreadableDatesAreRejected() {
        let data = Data(#"{"date": "31/01/2026"}"#.utf8)
        struct Row: Decodable { let date: Date }
        #expect(throws: DecodingError.self) { try SheetsCoding.makeDecoder().decode(Row.self, from: data) }
    }
}
