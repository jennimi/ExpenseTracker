//
//  MonthlyBudgetRepository.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 22/10/26.
//


import Supabase
import Foundation

class MonthlyBudgetRepository {
    func insertMonthlyBudget(_ monthlyBudget: MonthlyBudget) async throws {
        try await supabase
            .from("monthly_budget")
            .insert(monthlyBudget)
            .execute()
        }
    
    func getAllMonthlyBudget() async throws -> [MonthlyBudget] {
        try await supabase
            .from("monthly_budget")
            .select()
            .order("month", ascending: false)
            .execute()
            .value
    }
    
    func getMonthlyBudget(id: UUID) async throws -> MonthlyBudget {
        let response: [MonthlyBudget] = try await supabase
            .from("monthly_budget")
            .select()
            .eq("id", value: id)
            .single()
            .execute()
            .value
            
        // Safeguard
        guard let monthlyBudget = response.first else {
            throw NSError(domain: "Not Found", code: -1)
        }
        return monthlyBudget
    }
    
    func updateMonthlyBudget(_ monthlyBudget: MonthlyBudget) async throws {
        try await supabase
            .from("monthly_budget")
            .update(monthlyBudget)
            .eq("id", value: monthlyBudget.id)
            .execute()
    }
    
    func deleteMonthlyBudget(id: UUID) async throws {
        try await supabase
            .from("monthly_budget")
            .delete()
            .eq("id", value: id)
            .execute()
    }
}
