//
//  SaveInsteadRepository.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 22/10/26.
//

import Foundation

struct SaveInsteadRepository {
    private let tab = "save_instead"
    private let client: SheetsClient

    init(client: SheetsClient = .shared) {
        self.client = client
    }

    func insertSaveInstead(_ saveInstead: SaveInstead) async throws {
        try validate(saveInstead)
        try await client.insert(tab, saveInstead)
    }

    /// Newest first.
    func getAllSaveInstead() async throws -> [SaveInstead] {
        let items: [SaveInstead] = try await client.list(tab)
        return items.sorted {
            ($0.date, $0.created_at) > ($1.date, $1.created_at)
        }
    }

    func getSaveInstead(id: UUID) async throws -> SaveInstead {
        let items = try await getAllSaveInstead()
        guard let item = items.first(where: { $0.id == id }) else {
            throw SheetsError.notFound
        }
        return item
    }

    func updateSaveInstead(_ saveInstead: SaveInstead) async throws {
        try validate(saveInstead)
        try await client.update(tab, id: saveInstead.id, saveInstead)
    }

    func deleteSaveInstead(id: UUID) async throws {
        try await client.delete(tab, id: id)
    }

    private func validate(_ saveInstead: SaveInstead) throws {
        let title = saveInstead.title.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty, title.count <= 100 else {
            throw SheetsError.invalid("Title must be 1 to 100 characters.")
        }
        guard saveInstead.amount > 0 else {
            throw SheetsError.invalid("Amount must be above zero.")
        }
    }
}
