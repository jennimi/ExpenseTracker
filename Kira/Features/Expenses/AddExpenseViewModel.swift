//
//  AddExpenseViewModel.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 22/10/26.
//

import Foundation

@Observable
class AddExpenseViewModel {
    /// On: money "spent" on purpose without buying anything. Saved to the save_instead tab.
    var isSavedInstead: Bool = false
    var title: String = ""
    var amount: Int?
    var date: Date = Date()
    var note: String = ""

    var selectedCategoryKind: CategoryKind = .need
    var selectedSubcategoryId: UUID?
    private var allSubcategories: [SubCategory] = []

    var isSaving: Bool = false
    /// True until the subcategories arrive; the grid shows placeholder tiles meanwhile.
    var isLoadingSubcategories: Bool = true
    var showError: Bool = false
    var errorMessage: String = ""

    /// The entry being edited; nil when adding a new one.
    let original: Entry?
    var isEditing: Bool { original != nil }

    var subcategories: [SubCategory] {
        allSubcategories.filter { $0.kind == selectedCategoryKind }
    }

    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty &&
        (amount ?? 0) > 0 &&
        selectedSubcategoryId != nil
    }

    private let expenseRepo: ExpenseRepository
    private let saveInsteadRepo: SaveInsteadRepository
    private let subcategoryRepo: SubCategoryRepository

    init(editing original: Entry? = nil, defaultDate: Date = Date(), client: SheetsClient = .shared) {
        self.original = original
        expenseRepo = ExpenseRepository(client: client)
        saveInsteadRepo = SaveInsteadRepository(client: client)
        subcategoryRepo = SubCategoryRepository(client: client)
        date = defaultDate

        if let original {
            isSavedInstead = original.isSavedInstead
            title = original.title
            amount = original.amount
            date = original.date
            note = original.note ?? ""
            selectedSubcategoryId = original.subcategoryID
        }
    }

    /// Fetched once; switching Needs/Wants filters this list locally.
    func loadSubcategories() async {
        isLoadingSubcategories = true
        defer { isLoadingSubcategories = false }
        do {
            allSubcategories = try await subcategoryRepo.getAllSubCategory()
            // When editing, show the Needs/Wants side the entry belongs to.
            if let selected = allSubcategories.first(where: { $0.id == selectedSubcategoryId }) {
                selectedCategoryKind = selected.kind
            }
            selectFirstSubcategory()
        } catch {
            errorMessage = "Failed to load categories: \(error.localizedDescription)"
            showError = true
        }
    }

    /// Call when the Needs/Wants choice changes so the subcategory matches it.
    func selectFirstSubcategory() {
        if subcategories.contains(where: { $0.id == selectedSubcategoryId }) { return }
        selectedSubcategoryId = subcategories.first?.id
    }

    /// A subcategory was just created: show it and select it.
    func didCreate(_ subCategory: SubCategory) {
        allSubcategories.append(subCategory)
        allSubcategories.sort { $0.name.lowercased() < $1.name.lowercased() }
        selectedCategoryKind = subCategory.kind
        selectedSubcategoryId = subCategory.id
    }

    /// A subcategory was edited from the grid: show the new name/icon, and follow it
    /// to Needs or Wants if it moved and is the one selected.
    func didUpdate(_ subCategory: SubCategory) {
        guard let index = allSubcategories.firstIndex(where: { $0.id == subCategory.id }) else { return }
        allSubcategories[index] = subCategory
        allSubcategories.sort { $0.name.lowercased() < $1.name.lowercased() }
        if selectedSubcategoryId == subCategory.id {
            selectedCategoryKind = subCategory.kind
        }
    }

    /// Returns true only when the entry was saved, so the view knows whether to close.
    func save() async -> Bool {
        guard isValid, let amount, let subcategoryId = selectedSubcategoryId else { return false }

        isSaving = true
        defer { isSaving = false }

        let trimmedTitle = title.trimmingCharacters(in: .whitespaces)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = original?.id ?? UUID()
        let createdAt = original?.createdAt ?? Date()

        let entry: Entry
        if isSavedInstead {
            // Kept out of Needs/Wants and spending totals; it only adds to "Saved Instead".
            entry = .savedInstead(SaveInstead(
                id: id,
                title: trimmedTitle,
                amount: amount,
                date: date,
                subcategory_id: subcategoryId,
                created_at: createdAt,
                note: trimmedNote.isEmpty ? nil : trimmedNote
            ))
        } else {
            var icon: String?
            if case .expense(let old) = original { icon = old.icon }
            entry = .expense(Expense(
                id: id,
                title: trimmedTitle,
                amount: amount,
                date: date,
                subcategory_id: subcategoryId,
                icon: icon,   // nil: the icon comes from the subcategory
                note: trimmedNote.isEmpty ? nil : trimmedNote,
                created_at: createdAt
            ))
        }

        do {
            if let original, original.isSavedInstead == entry.isSavedInstead {
                try await update(entry)
            } else {
                try await insert(entry)
                // Switched between expense and saved instead: it moves to the other tab.
                // Insert first, so a failure never loses the entry.
                if let original { try await delete(original) }
            }
            return true
        } catch {
            errorMessage = "Failed to save: \(error.localizedDescription)"
            showError = true
            return false
        }
    }

    /// Deletes the entry being edited. Returns true on success.
    func deleteOriginal() async -> Bool {
        guard let original else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await delete(original)
            return true
        } catch {
            errorMessage = "Failed to delete: \(error.localizedDescription)"
            showError = true
            return false
        }
    }

    private func insert(_ entry: Entry) async throws {
        switch entry {
        case .expense(let expense): try await expenseRepo.insertExpense(expense)
        case .savedInstead(let item): try await saveInsteadRepo.insertSaveInstead(item)
        }
    }

    private func update(_ entry: Entry) async throws {
        switch entry {
        case .expense(let expense): try await expenseRepo.updateExpense(expense)
        case .savedInstead(let item): try await saveInsteadRepo.updateSaveInstead(item)
        }
    }

    private func delete(_ entry: Entry) async throws {
        switch entry {
        case .expense(let expense): try await expenseRepo.deleteExpense(id: expense.id)
        case .savedInstead(let item): try await saveInsteadRepo.deleteSaveInstead(id: item.id)
        }
    }
}
