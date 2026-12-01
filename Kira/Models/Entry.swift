//
//  Entry.swift
//  Kira
//
//  One row the Add Expense form can create or edit: a real expense, or a
//  "saved instead" (something you chose not to buy). They live in different tabs.
//

import Foundation

enum Entry: Identifiable, Equatable {
    case expense(Expense)
    case savedInstead(SaveInstead)

    var id: UUID {
        switch self {
        case .expense(let expense): return expense.id
        case .savedInstead(let item): return item.id
        }
    }

    var title: String {
        switch self {
        case .expense(let expense): return expense.title
        case .savedInstead(let item): return item.title
        }
    }

    var amount: Int {
        switch self {
        case .expense(let expense): return expense.amount
        case .savedInstead(let item): return item.amount
        }
    }

    var date: Date {
        switch self {
        case .expense(let expense): return expense.date
        case .savedInstead(let item): return item.date
        }
    }

    var subcategoryID: UUID {
        switch self {
        case .expense(let expense): return expense.subcategory_id
        case .savedInstead(let item): return item.subcategory_id
        }
    }

    var note: String? {
        switch self {
        case .expense(let expense): return expense.note
        case .savedInstead(let item): return item.note
        }
    }

    var createdAt: Date {
        switch self {
        case .expense(let expense): return expense.created_at
        case .savedInstead(let item): return item.created_at
        }
    }

    var isSavedInstead: Bool {
        if case .savedInstead = self { return true }
        return false
    }
}
