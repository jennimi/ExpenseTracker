//
//  ExpenseListView.swift
//  Kira
//
//  One category for a month: how much is left, a pie of where it went, then the history.
//  Tap an entry to edit, swipe to delete.
//

import Charts
import SwiftUI

struct ExpenseListView: View {
    @State private var viewModel: ExpenseListViewModel
    @State private var editingEntry: Entry?
    @State private var showAdd = false

    /// Called after an entry changes, so the Plan screen can refresh.
    let onChanged: () async -> Void

    init(month: Date, filter: ExpenseFilter, onChanged: @escaping () async -> Void = {}) {
        _viewModel = State(initialValue: ExpenseListViewModel(month: month, filter: filter))
        self.onChanged = onChanged
    }

    private var filter: ExpenseFilter { viewModel.filter }
    private var showsPlaceholder: Bool { viewModel.isLoading && !viewModel.hasLoaded }

    private var tint: Color {
        switch filter {
        case .needs: return .needs
        case .wants: return .wants
        case .savedInstead: return .savings
        case .all: return .accentPurple
        }
    }

    private var tintLight: Color {
        switch filter {
        case .needs: return .needsLight
        case .wants: return .wantsLight
        case .savedInstead: return .savings.opacity(0.15)
        case .all: return .accentPurple.opacity(0.15)
        }
    }

    var body: some View {
        List {
            SyncStatusBanner()
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .listRowBackground(Color.clear)
            }

            Section { summaryCard.loadingPlaceholder(showsPlaceholder) }

            if !viewModel.shares.isEmpty {
                Section { statisticsCard } header: { sectionTitle("Statistics") }
            }

            Section {
                if showsPlaceholder {
                    ForEach(0..<4, id: \.self) { _ in PlaceholderExpenseCard() }
                } else if viewModel.searchResults.isEmpty && !viewModel.isLoading {
                    Text(viewModel.entries.isEmpty ? emptyText : "No matches for \"\(viewModel.searchText)\".")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                ForEach(viewModel.days) { day in
                    ForEach(day.entries) { entry in
                        row(entry)
                    }
                }
            } header: {
                HStack {
                    sectionTitle("History")
                    Spacer()
                    Button {
                        showAdd = true
                    } label: {
                        Label("Add", systemImage: "plus")
                            .font(.body)
                            .textCase(nil)
                    }
                    .accessibilityIdentifier("listAddButton")
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background(.backgroundGray)
        .searchable(text: $viewModel.searchText, prompt: "Search title, note or subcategory")
        .navigationTitle(filter.navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
        .refreshable { await viewModel.load() }
        .reloadOnSync { await viewModel.load() }
        .sheet(item: $editingEntry) { entry in
            AddExpenseView(editing: entry) { await changed() }
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showAdd) {
            AddExpenseView(defaultDate: defaultDate) { await changed() }
                .presentationDragIndicator(.visible)
        }
    }

    private func changed() async {
        await viewModel.load()
        await onChanged()
    }

    private var defaultDate: Date {
        Month.isSame(viewModel.month, Date()) ? Date() : viewModel.month
    }

    private var emptyText: String {
        filter == .savedInstead ? "Nothing saved instead in \(Month.title(viewModel.month))."
                                : "No expenses in \(Month.title(viewModel.month))."
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.title2)
            .fontWeight(.bold)
            .foregroundStyle(Color.primary)
            .textCase(nil)
    }

    // MARK: - Safe to Spend

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if filter == .savedInstead {
                Text("Saved this month")
                    .font(.headline)
                Text(Money.rupiah(viewModel.total))
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(tint)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .accessibilityIdentifier("listTotal")
            } else {
                Text(filter == .all ? "Safe to Spend" : "Safe to Spend on \(filter.navigationTitle)")
                    .font(.headline)
                Text(Money.rupiah(viewModel.remaining ?? 0))
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle((viewModel.remaining ?? 0) < 0 ? .red : tint)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .accessibilityIdentifier("listRemaining")
                ProgressBar(
                    value: Double(viewModel.total),
                    total: Double(viewModel.limit ?? 0),
                    height: 12,
                    foregroundColor: (viewModel.remaining ?? 0) < 0 ? .red : tint,
                    backgroundColor: tintLight
                )
                HStack(spacing: 4) {
                    Text("used")
                    Text(Money.rupiah(viewModel.total))
                        .accessibilityIdentifier("listTotal")
                    Spacer()
                    Text(viewModel.limit.map { "out of \(Money.rupiah($0))" } ?? "no budget set")
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 12)
    }

    // MARK: - Statistics

    /// Pie slices: one per subcategory in shades of the category colour, plus what's left of the budget.
    private struct Slice: Identifiable {
        let id: String
        let name: String
        let percent: Int
        let value: Int
        let color: Color
    }

    private var slices: [Slice] {
        let shares = viewModel.shares
        var result = shares.enumerated().map { index, share in
            let fade = shares.count > 1 ? 1 - 0.65 * Double(index) / Double(shares.count - 1) : 1
            let base: Color = filter == .savedInstead ? .savings : (share.kind == .want ? .wants : (filter == .all && share.kind == nil ? .gray : .needs))
            return Slice(id: share.id.uuidString, name: share.name,
                         percent: Int((share.share * 100).rounded()),
                         value: share.amount, color: base.opacity(fade))
        }
        if let remaining = viewModel.remaining, remaining > 0, let limit = viewModel.limit, limit > 0 {
            result.append(Slice(id: "remaining", name: "Remaining",
                                percent: Int((Double(remaining) / Double(limit) * 100).rounded()),
                                value: remaining, color: Color(.systemGray5)))
        }
        return result
    }

    private var statisticsCard: some View {
        HStack(spacing: 20) {
            Chart(slices) { slice in
                SectorMark(angle: .value("Amount", slice.value))
                    .foregroundStyle(slice.color)
            }
            .frame(width: 130, height: 130)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(slices) { slice in
                    HStack(spacing: 8) {
                        Circle().fill(slice.color).frame(width: 14, height: 14)
                        Text("\(slice.name) - \(slice.percent)%")
                            .font(.footnote)
                            .lineLimit(2)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
    }

    // MARK: - History

    private func row(_ entry: Entry) -> some View {
        let subCategory = viewModel.subCategory(for: entry)
        let colors: (Color, Color) = {
            if entry.isSavedInstead { return (.savings, .savings.opacity(0.15)) }
            return subCategory?.kind == .need ? (.needs, .needsLight) : (.wants, .wantsLight)
        }()

        return Button {
            editingEntry = entry
        } label: {
            ExpenseCard(
                icon: subCategory?.icon ?? "square.grid.2x2.fill",
                title: entry.title,
                subCategory: subCategory?.name ?? "Uncategorised",
                amount: Double(entry.amount),
                date: entry.date.formatted(date: .long, time: .omitted),
                color: colors.0,
                colorLight: colors.1,
                pendingID: entry.id
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions {
            Button("Delete", role: .destructive) {
                Task {
                    if await viewModel.delete(entry) { await onChanged() }
                }
            }
        }
    }
}

#Preview {
    DemoPreview {
        NavigationStack {
            ExpenseListView(month: Date(), filter: .wants)
        }
    }
}
