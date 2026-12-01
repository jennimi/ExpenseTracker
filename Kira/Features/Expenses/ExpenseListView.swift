//
//  ExpenseListView.swift
//  Kira
//
//  Every entry of a month, grouped by day. Tap to edit, swipe to delete.
//

import SwiftUI

struct ExpenseListView: View {
    @State private var viewModel: ExpenseListViewModel
    @State private var editingEntry: Entry?

    /// Called after an entry changes, so the Plan screen can refresh.
    let onChanged: () async -> Void

    init(month: Date, filter: ExpenseFilter, onChanged: @escaping () async -> Void = {}) {
        _viewModel = State(initialValue: ExpenseListViewModel(month: month, filter: filter))
        self.onChanged = onChanged
    }

    var body: some View {
        List {
            Section {
                Picker("Show", selection: $viewModel.filter) {
                    ForEach(ExpenseFilter.allCases) { filter in
                        Text(filter.title).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                HStack {
                    Text(viewModel.filter == .savedInstead ? "Saved" : "Spent")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(Money.rupiah(viewModel.total))
                        .fontWeight(.bold)
                        .accessibilityIdentifier("listTotal")
                }
            }

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            ForEach(viewModel.days) { day in
                Section(day.day.formatted(.dateTime.weekday(.wide).day().month(.wide))) {
                    ForEach(day.entries) { entry in
                        row(entry)
                    }
                }
            }
        }
        .overlay {
            if viewModel.entries.isEmpty && !viewModel.isLoading && viewModel.errorMessage == nil {
                ContentUnavailableView(
                    emptyTitle,
                    systemImage: viewModel.filter == .savedInstead ? "leaf" : "tray",
                    description: Text(Month.title(viewModel.month))
                )
            }
        }
        .scrollContentBackground(.hidden)
        .background(.backgroundGray)
        .navigationTitle(viewModel.filter.navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
        .refreshable { await viewModel.load() }
        .sheet(item: $editingEntry) { entry in
            AddExpenseView(editing: entry) {
                await viewModel.load()
                await onChanged()
            }
            .presentationDragIndicator(.visible)
        }
    }

    private var emptyTitle: String {
        viewModel.filter == .savedInstead ? "Nothing saved instead" : "No expenses"
    }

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
                date: entry.date.formatted(date: .abbreviated, time: .omitted),
                color: colors.0,
                colorLight: colors.1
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
            ExpenseListView(month: Date(), filter: .all)
        }
    }
}
