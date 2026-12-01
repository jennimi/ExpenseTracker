//
//  SubCategoryRepository.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 22/10/26.
//

import Foundation

struct SubCategoryRepository {
    private let tab = "sub_category"
    private let client: SheetsClient

    init(client: SheetsClient = .shared) {
        self.client = client
    }
    private static let maxNameLength = 40

    func insertSubCategory(_ subCategory: SubCategory) async throws {
        try validate(subCategory)
        let existing = try await getAllSubCategory()
        if isDuplicate(subCategory, in: existing) {
            throw SheetsError.invalid("\"\(subCategory.name)\" already exists in \(subCategory.kind.displayName).")
        }
        try await client.insert(tab, subCategory)
    }

    /// Needs first, then Wants, each alphabetical.
    func getAllSubCategory() async throws -> [SubCategory] {
        let subCategories: [SubCategory] = try await client.list(tab)
        return subCategories.sorted {
            ($0.kind.rawValue, $0.name.lowercased()) < ($1.kind.rawValue, $1.name.lowercased())
        }
    }

    func getSubCategory(id: UUID) async throws -> SubCategory {
        let subCategories = try await getAllSubCategory()
        guard let subCategory = subCategories.first(where: { $0.id == id }) else {
            throw SheetsError.notFound
        }
        return subCategory
    }

    func updateSubCategory(_ subCategory: SubCategory) async throws {
        try validate(subCategory)
        let existing = try await getAllSubCategory()
        if isDuplicate(subCategory, in: existing) {
            throw SheetsError.invalid("\"\(subCategory.name)\" already exists in \(subCategory.kind.displayName).")
        }
        try await client.update(tab, id: subCategory.id, subCategory)
    }

    func deleteSubCategory(id: UUID) async throws {
        try await client.delete(tab, id: id)
    }

    // MARK: - Validation

    private func validate(_ subCategory: SubCategory) throws {
        let name = subCategory.name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.count <= Self.maxNameLength else {
            throw SheetsError.invalid("Name must be 1 to \(Self.maxNameLength) characters.")
        }
        guard !subCategory.icon.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw SheetsError.invalid("Pick an icon.")
        }
    }

    /// Same name (ignoring case and spaces) in the same kind, excluding the record itself.
    private func isDuplicate(_ subCategory: SubCategory, in existing: [SubCategory]) -> Bool {
        let name = subCategory.name.trimmingCharacters(in: .whitespaces).lowercased()
        return existing.contains {
            $0.id != subCategory.id &&
            $0.kind == subCategory.kind &&
            $0.name.trimmingCharacters(in: .whitespaces).lowercased() == name
        }
    }
}
