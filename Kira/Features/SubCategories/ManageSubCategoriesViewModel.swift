//
//  ManageSubCategoriesViewModel.swift
//  Kira
//
//  Every subcategory with how many entries use it. Deleting one that is in use
//  first moves its expenses and "saved instead" entries to another subcategory,
//  so nothing ends up Uncategorised.
//

import Foundation

@Observable
class ManageSubCategoriesViewModel {
    private(set) var subCategories: [SubCategory] = []
    private(set) var usage: [UUID: Int] = [:]
    var isLoading = false
    var errorMessage: String?

    private let subCategoryRepo: SubCategoryRepository
    private let expenseRepo: ExpenseRepository
    private let saveInsteadRepo: SaveInsteadRepository

    init(client: SheetsClient = .shared) {
        subCategoryRepo = SubCategoryRepository(client: client)
        expenseRepo = ExpenseRepository(client: client)
        saveInsteadRepo = SaveInsteadRepository(client: client)
    }

    func subCategories(of kind: CategoryKind) -> [SubCategory] {
        subCategories.filter { $0.kind == kind }
    }

    func usageCount(of subCategory: SubCategory) -> Int {
        usage[subCategory.id] ?? 0
    }

    /// Where a subcategory's entries can go when it is deleted: the same kind first.
    func moveTargets(for subCategory: SubCategory) -> [SubCategory] {
        let others = subCategories.filter { $0.id != subCategory.id }
        return others.filter { $0.kind == subCategory.kind } + others.filter { $0.kind != subCategory.kind }
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let subCategoriesTask = subCategoryRepo.getAllSubCategory()
            async let expensesTask = expenseRepo.getAllExpenses()
            async let savedTask = saveInsteadRepo.getAllSaveInstead()
            subCategories = try await subCategoriesTask
            let ids = try await expensesTask.map(\.subcategory_id) + savedTask.map(\.subcategory_id)
            usage = ids.reduce(into: [:]) { $0[$1, default: 0] += 1 }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Deletes `subCategory`. If entries use it, pass `target` to move them there first.
    /// Returns true on success.
    @discardableResult
    func delete(_ subCategory: SubCategory, movingEntriesTo target: SubCategory? = nil) async -> Bool {
        errorMessage = nil
        do {
            if let target {
                try await moveEntries(from: subCategory.id, to: target.id)
            } else if usageCount(of: subCategory) > 0 {
                errorMessage = "Choose where \"\(subCategory.name)\"'s entries should go first."
                return false
            }
            try await subCategoryRepo.deleteSubCategory(id: subCategory.id)
            await load()
            return true
        } catch {
            errorMessage = "Failed to delete: \(error.localizedDescription)"
            await load()   // some entries may have moved before the failure
            return false
        }
    }

    private func moveEntries(from oldID: UUID, to newID: UUID) async throws {
        // Fresh copies, in case something changed since the list loaded.
        async let expensesTask = expenseRepo.getAllExpenses()
        async let savedTask = saveInsteadRepo.getAllSaveInstead()

        for expense in try await expensesTask where expense.subcategory_id == oldID {
            try await expenseRepo.updateExpense(Expense(
                id: expense.id, title: expense.title, amount: expense.amount, date: expense.date,
                subcategory_id: newID, icon: expense.icon, note: expense.note, created_at: expense.created_at
            ))
        }
        for item in try await savedTask where item.subcategory_id == oldID {
            try await saveInsteadRepo.updateSaveInstead(SaveInstead(
                id: item.id, title: item.title, amount: item.amount, date: item.date,
                subcategory_id: newID, created_at: item.created_at, note: item.note
            ))
        }
    }
}
