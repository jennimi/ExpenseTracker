//
//  ExpenseSummary.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 22/10/26.
//
//  Pure calculations over data the caller already fetched.
//  Sheets has no server-side queries, so fetching once and reusing is much faster.
//

import Foundation

struct ExpenseSummary {
    func expenses(_ expenses: [Expense], in month: Date) -> [Expense] {
        expenses.filter {
            Calendar.current.isDate($0.date, equalTo: month, toGranularity: .month)
        }
    }

    func totalSpent(_ expenses: [Expense], in month: Date) -> Double {
        self.expenses(expenses, in: month).reduce(0) { $0 + Double($1.amount) }
    }

    /// Money "spent" on purpose without buying anything. Kept apart from all spending totals.
    func totalSaved(_ items: [SaveInstead], in month: Date) -> Double {
        items
            .filter { Calendar.current.isDate($0.date, equalTo: month, toGranularity: .month) }
            .reduce(0) { $0 + Double($1.amount) }
    }

    func spent(
        _ expenses: [Expense],
        subCategories: [SubCategory],
        kind: CategoryKind,
        in month: Date
    ) -> Double {
        let ids = Set(subCategories.filter { $0.kind == kind }.map(\.id))
        return self.expenses(expenses, in: month)
            .filter { ids.contains($0.subcategory_id) }
            .reduce(0) { $0 + Double($1.amount) }
    }

    /// Spending per subcategory for the month, biggest first. Shares add up to 1.
    /// Expenses whose subcategory no longer exists are grouped as "Uncategorised".
    func breakdown(
        _ expenses: [Expense],
        subCategories: [SubCategory],
        in month: Date
    ) -> [CategoryShare] {
        let monthExpenses = self.expenses(expenses, in: month)
        let total = monthExpenses.reduce(0) { $0 + $1.amount }
        guard total > 0 else { return [] }

        let byID = Dictionary(uniqueKeysWithValues: subCategories.map { ($0.id, $0) })
        let grouped = Dictionary(grouping: monthExpenses, by: \.subcategory_id)

        return grouped.map { id, items in
            let amount = items.reduce(0) { $0 + $1.amount }
            let subCategory = byID[id]
            return CategoryShare(
                id: id,
                name: subCategory?.name ?? "Uncategorised",
                icon: subCategory?.icon ?? "square.grid.2x2.fill",
                kind: subCategory?.kind,
                amount: amount,
                share: Double(amount) / Double(total)
            )
        }
        .sorted { ($0.amount, $1.name) > ($1.amount, $0.name) }
    }
}

struct CategoryShare: Identifiable, Equatable {
    let id: UUID
    let name: String
    let icon: String
    /// nil when the subcategory was deleted.
    let kind: CategoryKind?
    let amount: Int
    let share: Double
}
