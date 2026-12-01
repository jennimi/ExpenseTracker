//
//  ChatContext.swift
//  Kira
//
//  What Kira's chat knows: the instructions, plus a snapshot of the month's numbers.
//  Built fresh for every message, so answers match what's on screen.
//

import Foundation

struct ChatContext {
    let month: Date
    let budget: MonthlyBudget?
    let expenses: [Expense]
    let saved: [SaveInstead]
    let subCategories: [SubCategory]

    static let instructions = """
    You are Kira, the assistant inside a personal money-tracking app for one person. \
    Amounts are in Indonesian Rupiah (write them like Rp 150.000). Be warm, short and concrete: \
    a few sentences, no long lists unless asked.

    How the app works: the user sets a monthly budget split into Needs and Wants. Their headline \
    balance is "spendable" (Needs + Wants budget minus spending). Savings are set aside before \
    that and are not part of it. "Saved Instead" is money they chose not to spend on something; \
    it is never counted as spending.

    Only use the numbers in the snapshot below. If something isn't there, say you don't have it \
    instead of guessing. You can't add or change entries; point them to the app for that.
    """

    func systemPrompt(today: Date = Date()) -> String {
        Self.instructions + "\n\n" + snapshot(today: today)
    }

    func snapshot(today: Date) -> String {
        let summary = ExpenseSummary()
        let spent = Int(summary.totalSpent(expenses, in: month))
        let needs = Int(summary.spent(expenses, subCategories: subCategories, kind: .need, in: month))
        let wants = Int(summary.spent(expenses, subCategories: subCategories, kind: .want, in: month))
        let byID = Dictionary(uniqueKeysWithValues: subCategories.map { ($0.id, $0) })

        var lines = ["Today: \(today.formatted(.iso8601.year().month().day()))",
                     "Month in view: \(Month.title(month))"]

        if let budget {
            lines.append("Budget: Needs \(Money.rupiah(budget.needs_amount)), Wants \(Money.rupiah(budget.wants_amount)), spendable total \(Money.rupiah(budget.total_amount))")
            lines.append("Spent: Needs \(Money.rupiah(needs)), Wants \(Money.rupiah(wants)), total \(Money.rupiah(spent))")
            lines.append("Left: Needs \(Money.rupiah(budget.needs_amount - needs)), Wants \(Money.rupiah(budget.wants_amount - wants)), total \(Money.rupiah(budget.total_amount - spent))")
        } else {
            lines.append("No budget set for this month. Spent so far: \(Money.rupiah(spent))")
        }

        let breakdown = summary.breakdown(expenses, subCategories: subCategories, in: month)
        if !breakdown.isEmpty {
            lines.append("By subcategory: " + breakdown.map { "\($0.name) \(Money.rupiah($0.amount))" }.joined(separator: ", "))
        }
        lines.append("Saved Instead this month: \(Money.rupiah(summary.totalSaved(saved, in: month))); all time: \(Money.rupiah(saved.reduce(0) { $0 + $1.amount }))")

        let recent = summary.expenses(expenses, in: month).sorted { $0.date > $1.date }.prefix(15)
        if !recent.isEmpty {
            lines.append("Expenses this month, newest first:")
            for expense in recent {
                let name = byID[expense.subcategory_id]?.name ?? "Uncategorised"
                lines.append("- \(expense.date.formatted(.iso8601.year().month().day())) \(expense.title) (\(name)) \(Money.rupiah(expense.amount))")
            }
        }
        return lines.joined(separator: "\n")
    }
}
