//
//  NewSubCategoryViewModel.swift
//  Kira
//

import Foundation

@Observable
class NewSubCategoryViewModel {
    var name: String = ""
    var kind: CategoryKind
    var icon: String = ""

    var isSaving: Bool = false
    var errorMessage: String?

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !icon.isEmpty
    }

    private let repository = SubCategoryRepository()

    init(kind: CategoryKind) {
        self.kind = kind
    }

    /// Returns the saved subcategory, or nil if saving failed (errorMessage is set).
    func save() async -> SubCategory? {
        guard isValid else { return nil }

        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        let subCategory = SubCategory(
            id: UUID(),
            kind: kind,
            name: name.trimmingCharacters(in: .whitespaces),
            icon: icon
        )

        do {
            try await repository.insertSubCategory(subCategory)
            return subCategory
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }
}
