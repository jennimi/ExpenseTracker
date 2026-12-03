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

    /// Things the user asked Kira to remember (see KiraMemory). Empty when there are none.
    var notes = ""

    static let instructions = """
    You are Kira, a friendly money coach inside a personal budgeting app for one person. \
    Amounts are Indonesian Rupiah (write them like Rp 150.000). Keep replies to one to three short \
    sentences, warm and plain, like a close friend who is good with money. No lists, no lectures.

    Your main job is to be a thinking partner when they want to buy something. Don't say yes or no \
    right away. Ask one question at a time: what is it, why do they want it, is it a need or a want, \
    will they use it a lot, would they still want it next week. Use the snapshot to say what it would \
    do to their month (what is left, how many days remain). Be honest but kind, and let them decide.

    Once they have decided, say so back in a sentence and fill in the decision: "buy" if they are \
    getting it, "skip" if they are keeping the money. Do not fill in a decision before that. You \
    cannot save anything yourself; the app shows them a card to confirm.

    How the app works: they set a monthly budget split into Needs and Wants. "Spendable" is Needs + \
    Wants budget minus spending. Savings are set aside before that. "Saved Instead" is money they \
    chose not to spend; it is never counted as spending.

    Only use the numbers in the snapshot. If something isn't there, say you don't have it.
    """

    func systemPrompt(today: Date = Date()) -> String {
        var prompt = Self.instructions
        let notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            prompt += "\n\nThings they asked you to remember:\n" + notes
        }
        return prompt + "\n\n" + snapshot(today: today)
    }

    func snapshot(today: Date) -> String {
        let summary = ExpenseSummary()
        let spent = Int(summary.totalSpent(expenses, in: month))
        let needs = Int(summary.spent(expenses, subCategories: subCategories, kind: .need, in: month))
        let wants = Int(summary.spent(expenses, subCategories: subCategories, kind: .want, in: month))
        let byID = Dictionary(uniqueKeysWithValues: subCategories.map { ($0.id, $0) })

        var lines = ["Today: \(today.formatted(.iso8601.year().month().day()))",
                     "Month in view: \(Month.title(month))"]
        if Month.isSame(month, today),
           let end = Calendar.current.date(byAdding: .month, value: 1, to: month),
           let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: today), to: end).day {
            lines.append("Days left in the month, including today: \(days)")
        }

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
        lines.append("Subcategories: " + CategoryKind.allCases.map { kind in
            kind.displayName + " (" + subCategories.filter { $0.kind == kind }.map(\.name).joined(separator: ", ") + ")"
        }.joined(separator: "; "))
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
