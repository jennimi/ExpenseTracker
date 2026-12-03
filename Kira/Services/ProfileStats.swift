//
//  ProfileStats.swift
//  Kira
//
//  All-time numbers for the Profile screen, from data the caller already fetched.
//

import Foundation

struct ProfileStats: Equatable {
    /// Everything ever logged as "saved instead".
    var savedAllTime: Int = 0
    var entriesLogged: Int = 0
    /// The month of the earliest entry or budget; nil when there's nothing yet.
    var trackingSince: Date?
    /// Finished months with a budget, and how many of them stayed within it.
    var monthsBudgeted: Int = 0
    var monthsUnderBudget: Int = 0
    /// Days in a row, ending today (or yesterday, so it isn't lost before today's first entry),
    /// with at least one expense or saved-instead entry.
    var streakDays: Int = 0

    init() {}

    init(
        expenses: [Expense],
        saved: [SaveInstead],
        budgets: [MonthlyBudget],
        today: Date = Date(),
        calendar: Calendar = .current
    ) {
        savedAllTime = saved.reduce(0) { $0 + $1.amount }
        entriesLogged = expenses.count + saved.count

        let dates = expenses.map(\.date) + saved.map(\.date) + budgets.map(\.month)
        trackingSince = dates.min().map(Month.start(of:))

        // Only months that are over: the current one can still change.
        let thisMonth = Month.start(of: today)
        let finished = budgets.filter { Month.start(of: $0.month) < thisMonth }
        monthsBudgeted = finished.count
        monthsUnderBudget = finished.filter { budget in
            let spent = expenses
                .filter { Month.isSame($0.date, budget.month) }
                .reduce(0) { $0 + $1.amount }
            return spent <= budget.total_amount
        }.count

        let loggedDays = Set((expenses.map(\.date) + saved.map(\.date)).map(calendar.startOfDay(for:)))
        var day = calendar.startOfDay(for: today)
        if !loggedDays.contains(day) {
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        var streak = 0
        while loggedDays.contains(day) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        streakDays = streak
    }
}

/// Every expense and saved-instead entry as a CSV file, newest first, for Numbers, Excel or Sheets.
enum CSVExport {
    static let header = ["Date", "Type", "Title", "Amount", "Category", "Subcategory", "Note"]

    static func make(expenses: [Expense], saved: [SaveInstead], subCategories: [SubCategory]) -> String {
        let byID = Dictionary(uniqueKeysWithValues: subCategories.map { ($0.id, $0) })
        // Dates are stored as local midnight; the default ISO style is UTC and would show the day before.
        let dateFormat = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()

        let rows: [(Date, Date, [String])] =
            expenses.map { expense in
                let sub = byID[expense.subcategory_id]
                return (expense.date, expense.created_at, [
                    expense.date.formatted(dateFormat), "Expense", expense.title, String(expense.amount),
                    sub?.kind.displayName ?? "", sub?.name ?? "Uncategorised", expense.note ?? ""
                ])
            } +
            saved.map { item in
                let sub = byID[item.subcategory_id]
                return (item.date, item.created_at, [
                    item.date.formatted(dateFormat), "Saved Instead", item.title, String(item.amount),
                    sub?.kind.displayName ?? "", sub?.name ?? "Uncategorised", item.note ?? ""
                ])
            }

        let lines = [header] + rows
            .sorted { ($0.0, $0.1) > ($1.0, $1.1) }
            .map(\.2)
        return lines.map { $0.map(escape).joined(separator: ",") }.joined(separator: "\n") + "\n"
    }

    /// Quotes a field when it holds a comma, quote or line break; quotes inside are doubled.
    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
