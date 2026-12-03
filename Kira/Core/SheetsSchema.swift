//
//  SheetsSchema.swift
//  Kira
//
//  Column layout of each tab, plus first-run setup that creates missing tabs,
//  writes their header rows and seeds starter data.
//

import Foundation

enum SheetsSchema {
    static let tabOrder = ["expense", "sub_category", "monthly_budget", "save_instead"]

    private static let columns: [String: [String]] = [
        "expense": ["id", "title", "amount", "date", "subcategory_id", "icon", "note", "created_at"],
        "sub_category": ["id", "kind", "name", "icon"],
        "monthly_budget": ["id", "month", "total_amount", "needs_amount", "wants_amount"],
        // New columns go at the end so existing data never shifts (see upgradeHeaders).
        "save_instead": ["id", "title", "amount", "date", "subcategory_id", "created_at", "note"]
    ]

    static func headers(for tab: String) throws -> [String] {
        guard let headers = columns[tab] else { throw SheetsError.invalid("Unknown tab: \(tab)") }
        return headers
    }
}

extension SheetsClient {
    /// Creates any missing tabs with headers and adds new columns to existing ones.
    /// Newly created tabs get starter data; existing rows are never touched,
    /// so deleting a seed row on purpose sticks.
    /// Offline, it's fine as long as it has succeeded once before on this phone.
    func bootstrap() async throws {
        guard let store else { return try await bootstrapSheet() }
        do {
            try await bootstrapSheet()
            store.markOnline()
            store.markBootstrapped()
        } catch where error.isOffline {
            store.markOffline()
            guard store.isBootstrapped else { throw SheetsError.offline }
        }
    }

    private func bootstrapSheet() async throws {
        let meta = try await request(
            "GET", "",
            query: [URLQueryItem(name: "fields", value: "sheets.properties.title")]
        )
        let sheets = meta["sheets"] as? [[String: Any]] ?? []
        let existing = Set(sheets.compactMap { ($0["properties"] as? [String: Any])?["title"] as? String })
        let missing = SheetsSchema.tabOrder.filter { !existing.contains($0) }

        try await upgradeHeaders(of: SheetsSchema.tabOrder.filter { existing.contains($0) })
        if !missing.isEmpty { try await createTabs(missing) }
    }

    /// Append-only: if a tab's header row is the start of the expected one,
    /// the new column names are written after it. Any other layout is left alone.
    private func upgradeHeaders(of tabs: [String]) async throws {
        guard !tabs.isEmpty else { return }

        let json = try await request(
            "GET", "/values:batchGet",
            query: tabs.map { URLQueryItem(name: "ranges", value: "\($0)!1:1") }
        )
        let ranges = json["valueRanges"] as? [[String: Any]] ?? []

        for (tab, range) in zip(tabs, ranges) {
            let current = ((range["values"] as? [[Any]])?.first ?? []).compactMap { $0 as? String }
            let expected = try SheetsSchema.headers(for: tab)
            guard current.count < expected.count, Array(expected.prefix(current.count)) == current else { continue }

            _ = try await request(
                "PUT",
                "/values/\(tab)!A1:\(Self.lastColumn(of: expected))1",
                query: Self.rawInput,
                body: ["values": [expected]]
            )
        }
    }

    private func createTabs(_ missing: [String]) async throws {
        let addSheets = missing.map { ["addSheet": ["properties": ["title": $0]]] }
        _ = try await request("POST", ":batchUpdate", body: ["requests": addSheets])

        for tab in missing {
            let headers = try SheetsSchema.headers(for: tab)
            _ = try await request(
                "PUT",
                "/values/\(tab)!A1:\(Self.lastColumn(of: headers))1",
                query: Self.rawInput,
                body: ["values": [headers]]
            )
        }

        if missing.contains("sub_category") { try await seedSubCategories() }
        if missing.contains("monthly_budget") { try await seedCurrentMonthBudget() }
    }

    private func seedSubCategories() async throws {
        let defaults: [(CategoryKind, String, String)] = [
            (.need, "Groceries", "cart.fill"),
            (.need, "Transport", "car.fill"),
            (.need, "Bills & Utilities", "bolt.fill"),
            (.need, "Personal Care", "bubbles.and.sparkles.fill"),
            (.need, "Other", "ellipsis.circle.fill"),
            (.want, "Dining Out", "fork.knife"),
            (.want, "Entertainment", "ticket.fill"),
            (.want, "Shopping", "bag.fill"),
            (.want, "Subscriptions", "icloud.fill"),
            (.want, "Other", "ellipsis.circle.fill")
        ]
        for (kind, name, icon) in defaults {
            try await insert("sub_category", SubCategory(id: UUID(), kind: kind, name: name, icon: icon))
        }
    }

    /// Placeholder 50/30 split of 5.800.000 (savings kept out of the headline). Edit it in the sheet.
    private func seedCurrentMonthBudget() async throws {
        let calendar = Calendar.current
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: Date())) ?? Date()
        let budget = MonthlyBudget(
            id: UUID(),
            month: monthStart,
            total_amount: 4_640_000,
            needs_amount: 2_900_000,
            wants_amount: 1_740_000
        )
        try await insert("monthly_budget", budget)
    }
}
