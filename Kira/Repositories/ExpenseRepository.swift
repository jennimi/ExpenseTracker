//
//  ExpenseRepository.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 22/10/26.
//

import Supabase
import Foundation

class ExpenseRepository {
    func insertExpense(_ expense: Expense) async throws {
        try await supabase
            .from("expense")
            .insert(expense)
            .execute()
        }
    
    func getAllExpenses() async throws -> [Expense] {
        try await supabase
            .from("expense")
            .select()
            .order("date", ascending: false)
            .execute()
            .value
    }
    
    func getExpense(id: UUID) async throws -> Expense {
        let response: [Expense] = try await supabase
            .from("expense")
            .select()
            .eq("id", value: id)
            .single()
            .execute()
            .value
            
        // Safeguard
        guard let expense = response.first else {
            throw NSError(domain: "Not Found", code: -1)
        }
        return expense
    }
    
    func updateExpense(_ expense: Expense) async throws {
        try await supabase
            .from("expense")
            .update(expense)
            .eq("id", value: expense.id)
            .execute()
    }
    
    func deleteExpense(id: UUID) async throws {
        try await supabase
            .from("expense")
            .delete()
            .eq("id", value: id)
            .execute()
    }
}
