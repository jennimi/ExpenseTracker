//
//  ProfileViewModel.swift
//  Kira
//

import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// The CSV handed to the share sheet.
struct ExpensesCSV: Transferable {
    let text: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { Data($0.text.utf8) }
            .suggestedFileName("Kira expenses.csv")
    }
}

@Observable
class ProfileViewModel {
    private(set) var stats = ProfileStats()
    private(set) var subCategoryCount = 0
    private(set) var csv: ExpensesCSV?
    var isLoading = false
    private(set) var hasLoaded = false
    var errorMessage: String?

    private let client: SheetsClient
    private let expenseRepo: ExpenseRepository
    private let saveInsteadRepo: SaveInsteadRepository
    private let subCategoryRepo: SubCategoryRepository
    private let budgetRepo: MonthlyBudgetRepository

    init(client: SheetsClient = .shared) {
        self.client = client
        expenseRepo = ExpenseRepository(client: client)
        saveInsteadRepo = SaveInsteadRepository(client: client)
        subCategoryRepo = SubCategoryRepository(client: client)
        budgetRepo = MonthlyBudgetRepository(client: client)
    }

    /// The real spreadsheet in Google Sheets; nil for the demo's in-memory one.
    var spreadsheetURL: URL? {
        #if DEBUG
        if DemoMode.isOn { return nil }
        #endif
        guard client.isConfigured else { return nil }
        return URL(string: "https://docs.google.com/spreadsheets/d/\(client.spreadsheetID)")
    }

    var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let expensesTask = expenseRepo.getAllExpenses()
            async let savedTask = saveInsteadRepo.getAllSaveInstead()
            async let subCategoriesTask = subCategoryRepo.getAllSubCategory()
            async let budgetsTask = budgetRepo.getAllMonthlyBudget()
            let expenses = try await expensesTask
            let saved = try await savedTask
            let subCategories = try await subCategoriesTask
            let budgets = try await budgetsTask

            stats = ProfileStats(expenses: expenses, saved: saved, budgets: budgets)
            subCategoryCount = subCategories.count
            hasLoaded = true
            csv = ExpensesCSV(text: CSVExport.make(expenses: expenses, saved: saved, subCategories: subCategories))
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
