//
//  SubCategoryRepository.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 22/10/26.
//

import Supabase
import Foundation

class SubCategoryRepository {
    func insertSubCategory(_ subCategory: SubCategory) async throws {
        try await supabase
            .from("sub_category")
            .insert(subCategory)
            .execute()
        }
    
    func getAllSubCategory() async throws -> [SubCategory] {
        try await supabase
            .from("sub_category")
            .select()
            .order("created_at", ascending: false)
            .execute()
            .value
    }
    
    func getSubCategory(id: UUID) async throws -> SubCategory {
        let response: [SubCategory] = try await supabase
            .from("sub_category")
            .select()
            .eq("id", value: id)
            .single()
            .execute()
            .value
            
        // Safeguard
        guard let subCategory = response.first else {
            throw NSError(domain: "Not Found", code: -1)
        }
        return subCategory
    }
    
    func updateSubCategory(_ subCategory: SubCategory) async throws {
        try await supabase
            .from("sub_category")
            .update(subCategory)
            .eq("id", value: subCategory.id)
            .execute()
    }
    
    func deleteSubCategory(id: UUID) async throws {
        try await supabase
            .from("sub_category")
            .delete()
            .eq("id", value: id)
            .execute()
    }
}
