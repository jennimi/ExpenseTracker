//
//  SubCategoryEditorViewModel.swift
//  Kira
//
//  Create a subcategory, or rename / re-icon / move an existing one between Needs and Wants.
//

import Foundation

@Observable
class SubCategoryEditorViewModel {
    var name: String = ""
    var kind: CategoryKind
    var icon: String = ""

    var isSaving: Bool = false
    var errorMessage: String?

    /// The subcategory being edited; nil when creating a new one.
    let original: SubCategory?
    var isEditing: Bool { original != nil }

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !icon.isEmpty
    }

    /// Nothing to save when editing and every field is unchanged.
    var hasChanges: Bool {
        guard let original else { return true }
        return original.name != name.trimmingCharacters(in: .whitespaces)
            || original.kind != kind
            || original.icon != icon
    }

    /// Editing moved it between Needs and Wants, so its past entries move with it.
    var changesKind: Bool {
        original.map { $0.kind != kind } ?? false
    }

    private let repository: SubCategoryRepository

    init(kind: CategoryKind, client: SheetsClient = .shared) {
        self.kind = kind
        original = nil
        repository = SubCategoryRepository(client: client)
    }

    init(editing subCategory: SubCategory, client: SheetsClient = .shared) {
        original = subCategory
        name = subCategory.name
        kind = subCategory.kind
        icon = subCategory.icon
        repository = SubCategoryRepository(client: client)
    }

    /// Returns the saved subcategory, or nil if saving failed (errorMessage is set).
    func save() async -> SubCategory? {
        guard isValid else { return nil }

        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        let subCategory = SubCategory(
            id: original?.id ?? UUID(),
            kind: kind,
            name: name.trimmingCharacters(in: .whitespaces),
            icon: icon
        )

        do {
            if isEditing {
                if hasChanges { try await repository.updateSubCategory(subCategory) }
            } else {
                try await repository.insertSubCategory(subCategory)
            }
            return subCategory
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }
}
