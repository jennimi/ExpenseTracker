//
//  DemoMode.swift
//  Kira
//
//  Runs the app against FakeSheetsServer with sample data, so it works without a
//  spreadsheet: launch with the argument -KiraDemo (UI tests do), or wrap a preview
//  in DemoPreview. Debug builds only.
//

#if DEBUG
import SwiftUI

enum DemoMode {
    static let launchArgument = "-KiraDemo"
    private(set) static var isOn = false
    /// The demo's sheet, so Profile can pretend the connection dropped.
    private(set) static var server: FakeSheetsServer?

    /// Points the app at a fresh in-memory sheet. Call before any screen loads data.
    static func start() {
        let server = FakeSheetsServer(spreadsheetID: "demo-\(UUID().uuidString)")
        self.server = server
        SheetsClient.shared = server.makeClient(store: OfflineStore(fileURL: nil))
        // Chat answers come from a stand-in too, so the demo doesn't need the downloaded model.
        ChatEngines.shared = FakeChatEngine(defaultAnswer: "You're doing fine: about 17% of your budget is used. Groceries is your biggest category.")
        isOn = true
    }

    /// Launched with -KiraOffline (UI tests): the connection "drops" once the sample data
    /// has loaded once, like a phone that used Kira online before.
    static func applyLaunchOptions() async {
        guard ProcessInfo.processInfo.arguments.contains("-KiraOffline") else { return }
        await PlanViewModel().loadData()
        server?.isOffline = true
    }

    /// Bootstraps the sheet, then adds this month's sample entries and last month's budget.
    /// Amounts are fixed so UI tests can check the totals.
    static func seedSampleData(client: SheetsClient? = nil) async throws {
        let client = client ?? SheetsClient.shared
        try await client.bootstrap()

        let subCategories = try await SubCategoryRepository(client: client).getAllSubCategory()
        func id(_ name: String, _ kind: CategoryKind) -> UUID {
            subCategories.first { $0.name == name && $0.kind == kind }!.id
        }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let monthStart = Month.start(of: today)
        // Spread over the days that have already happened this month.
        func day(_ offset: Int) -> Date {
            max(monthStart, calendar.date(byAdding: .day, value: -offset, to: today) ?? today)
        }

        let expenses = ExpenseRepository(client: client)
        let samples: [(String, Int, Int, UUID)] = [
            ("Weekly groceries", 350_000, 0, id("Groceries", .need)),
            ("Lunch with team", 85_000, 0, id("Dining Out", .want)),
            ("Electricity token", 200_000, 2, id("Bills & Utilities", .need)),
            ("Gojek to office", 45_000, 3, id("Transport", .need)),
            ("Movie night", 120_000, 5, id("Entertainment", .want))
        ]
        for (index, sample) in samples.enumerated() {
            try await expenses.insertExpense(Expense(
                id: UUID(), title: sample.0, amount: sample.1, date: day(sample.2),
                subcategory_id: sample.3, icon: nil, note: nil,
                created_at: Date().addingTimeInterval(Double(-index))
            ))
        }

        try await SaveInsteadRepository(client: client).insertSaveInstead(SaveInstead(
            id: UUID(), title: "Sneakers", amount: 900_000, date: day(1),
            subcategory_id: id("Shopping", .want), created_at: Date(), note: nil
        ))

        try await MonthlyBudgetRepository(client: client).insertMonthlyBudget(MonthlyBudget(
            id: UUID(), month: Month.adding(-1, to: monthStart),
            total_amount: 4_000_000, needs_amount: 2_500_000, wants_amount: 1_500_000
        ))
    }
}

/// Shows `content` once a demo sheet with sample data is ready. For #Preview only.
struct DemoPreview<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var isReady = false

    var body: some View {
        if isReady {
            content()
        } else {
            ProgressView()
                .task {
                    DemoMode.start()
                    try? await DemoMode.seedSampleData()
                    isReady = true
                }
        }
    }
}
#endif
