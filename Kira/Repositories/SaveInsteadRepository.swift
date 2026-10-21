//
//  SaveInsteadRepository.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 22/10/26.
//

import Supabase
import Foundation

class SaveInsteadRepository {
    func insertSaveInstead(_ saveInstead: SaveInstead) async throws {
        try await supabase
            .from("save_instead")
            .insert(saveInstead)
            .execute()
        }
    
    func getAllSaveInstead() async throws -> [SaveInstead] {
        try await supabase
            .from("save_instead")
            .select()
            .order("date", ascending: false)
            .execute()
            .value
    }
    
    func getSaveInstead(id: UUID) async throws -> SaveInstead {
        let response: [SaveInstead] = try await supabase
            .from("save_instead")
            .select()
            .eq("id", value: id)
            .single()
            .execute()
            .value
            
        // Safeguard
        guard let saveInstead = response.first else {
            throw NSError(domain: "Not Found", code: -1)
        }
        return saveInstead
    }
    
    func updateSaveInstead(_ saveInstead: SaveInstead) async throws {
        try await supabase
            .from("save_instead")
            .update(saveInstead)
            .eq("id", value: saveInstead.id)
            .execute()
    }
    
    func deleteSaveInstead(id: UUID) async throws {
        try await supabase
            .from("save_instead")
            .delete()
            .eq("id", value: id)
            .execute()
    }
}
