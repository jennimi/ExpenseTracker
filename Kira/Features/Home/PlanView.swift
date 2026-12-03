//
//  PlanView.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 15/10/26.
//

import SwiftUI

struct PlanView: View {
    @State private var viewModel = PlanViewModel()
    @State private var showAddExpense = false
    @State private var showBudgetEditor = false
    @State private var editingEntry: Entry?
    @State private var showProfile = false
    @AppStorage(UserProfile.nameKey) private var profileName = ""

    private var month: Binding<Date> {
        Binding(get: { viewModel.currentMonth }, set: { viewModel.currentMonth = $0 })
    }

    private var isMissingBudget: Bool {
        viewModel.hasLoadedCurrentMonth && viewModel.monthlyBudget == nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading) {
                    HStack() {
                        VStack(alignment: .leading) {
                            if let firstName = profileName.split(separator: " ").first {
                                Text("Hi, \(firstName)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Text("Budget Plan")
                                .font(.title)
                                .fontWeight(.bold)
                            MonthSwitcher(month: month)
                        }
                        Spacer()
                        Button {
                            showProfile = true
                        } label: {
                            ProfileAvatar(name: profileName, size: 40)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Profile")
                        .accessibilityIdentifier("profileButton")
                    }

                    SyncStatusBanner()
                        .padding(.top, 8)

                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .padding(.top, 4)
                    }

                    Spacer(minLength: 24)

                    VStack(){
                        HStack {
                            Text("Your Balance")
                                .font(.callout)
                            Spacer()
                            Button {
                                showBudgetEditor = true
                            } label: {
                                Image(systemName: "pencil")
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Edit budget")
                            .accessibilityIdentifier("editBudgetButton")
                        }
                        if isMissingBudget {
                            HStack {
                                Text("No budget for \(viewModel.currentMonth.formatted(.dateTime.month(.wide))) yet.")
                                    .font(.callout)
                                Spacer()
                                Button("Set Budget") { showBudgetEditor = true }
                                    .font(.callout.weight(.semibold))
                                    .buttonStyle(.borderedProminent)
                                    .tint(.accentDarkPurple)
                            }
                            .padding(.vertical, 6)
                        } else {
                            HStack(alignment: .lastTextBaseline) {
                                Text(Money.rupiah(viewModel.totalRemaining))
                                    .font(.title)
                                    .fontWeight(.bold)
                                    .accessibilityIdentifier("balanceRemaining")
                                Text("/")
                                Text(Money.rupiah(viewModel.monthlyBudget?.total_amount ?? 0))
                                    .accessibilityIdentifier("balanceTotal")
                                Spacer()
                            }
                            .fontWeight(.semibold)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                            .loadingPlaceholder(viewModel.showsPlaceholder)
                        }
                        Button {
                            showAddExpense = true
                        } label: {
                            HStack {
                                Spacer()
                                Image(systemName: "plus.circle")
                                Text("Add Expense")
                                    .font(.callout)
                                Spacer()
                            }
                            .padding(.vertical, 12)
                            .background(.accentDarkPurple)
                            .cornerRadius(12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)   // keeps the white text instead of the default button tint
                        .accessibilityIdentifier("addExpenseButton")
                    }
                    .padding()
                    .foregroundStyle(.white)
                    .background(.accentPurple)
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(.accentDarkPurple, lineWidth: 1)
                    )
                
                    Spacer(minLength: 24)
                
                    Text("Category")
                        .font(.title2)
                        .fontWeight(.bold)
                
                    VStack(spacing: 12){
                        NavigationLink(value: ExpenseFilter.needs) {
                            CategoryCard(
                                icon: "list.bullet.clipboard.fill",
                                title: "Needs",
                                remaining: viewModel.needsRemaining,
                                budget: Double(viewModel.monthlyBudget?.needs_amount ?? 0),
                                color: .needs,
                                colorLight: .needsLight
                            )
                        }
                        .accessibilityIdentifier("needsCard")
                        NavigationLink(value: ExpenseFilter.wants) {
                            CategoryCard(
                                icon: "cart.fill",
                                title: "Wants",
                                remaining: viewModel.wantsRemaining,
                                budget: Double(viewModel.monthlyBudget?.wants_amount ?? 0),
                                color: .wants,
                                colorLight: .wantsLight
                            )
                        }
                        .accessibilityIdentifier("wantsCard")
                        NavigationLink(value: ExpenseFilter.savedInstead) {
                            SavedInsteadCard(amount: viewModel.savedThisMonth)
                        }
                        .accessibilityIdentifier("savedInsteadCard")
                    }
                    .buttonStyle(.plain)
                    .loadingPlaceholder(viewModel.showsPlaceholder)

                    Spacer(minLength: 24)

                    HStack() {
                        Text("Recent Expenses")
                            .font(.title2)
                            .fontWeight(.bold)
                        Spacer()
                        NavigationLink(value: ExpenseFilter.all) {
                            HStack {
                                Text("Show all")
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12))
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("showAllButton")
                    }
                
                    VStack() {
                        if viewModel.showsPlaceholder {
                            PlaceholderExpenseCard()
                            Divider()
                            PlaceholderExpenseCard()
                        } else if viewModel.recentExpenses.isEmpty {
                            Text("No expenses yet. Tap Add Expense to log your first one.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        ForEach(viewModel.showsPlaceholder ? [] : viewModel.recentExpenses, id: \.id) { expense in
                            let subCategory = viewModel.subCategories[expense.subcategory_id]
                            let isNeed = subCategory?.kind == .need
                            Button {
                                editingEntry = .expense(expense)
                            } label: {
                                ExpenseCard(
                                    icon: subCategory?.icon ?? "square.grid.2x2.fill",
                                    title: expense.title,
                                    subCategory: subCategory?.name ?? "Uncategorised",
                                    amount: Double(expense.amount),
                                    date: expense.date.formatted(date: .abbreviated, time: .omitted),
                                    color: isNeed ? .needs : .wants,
                                    colorLight: isNeed ? .needsLight : .wantsLight,
                                    pendingID: expense.id
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if expense.id != viewModel.recentExpenses.last?.id {
                                Divider()
                            }
                        }
                    }
                    .padding()
                    .background(.cardBackground)
                    .cornerRadius(12)
                }
                .padding()
            }
            .background(.backgroundGray)
            .refreshable { await viewModel.loadData() }
            .reloadOnSync { await viewModel.loadData() }
            .animation(.default, value: SheetsClient.shared.store?.isOffline)
            .animation(.default, value: SheetsClient.shared.store?.pendingCount)
            .navigationDestination(for: ExpenseFilter.self) { filter in
                ExpenseListView(
                    month: viewModel.currentMonth,
                    filter: filter,
                    onChanged: { await viewModel.loadData() }
                )
            }
        }
        .task(id: viewModel.currentMonth) {
            await viewModel.loadData()
        }
        .sheet(isPresented: $showAddExpense) {
            AddExpenseView(defaultDate: defaultEntryDate, onSaved: { await viewModel.loadData() })
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $editingEntry) { entry in
            AddExpenseView(editing: entry, onSaved: { await viewModel.loadData() })
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showProfile) {
            ProfileView(onDismiss: { await viewModel.loadData() })
        }
        .sheet(isPresented: $showBudgetEditor) {
            BudgetEditorView(month: viewModel.currentMonth, onSaved: { await viewModel.loadData() })
                .presentationDragIndicator(.visible)
        }
    }

    /// Today when looking at this month; otherwise the 1st of the month on screen,
    /// so an expense added while browsing October lands in October.
    private var defaultEntryDate: Date {
        Month.isSame(viewModel.currentMonth, Date()) ? Date() : viewModel.currentMonth
    }
}

struct ExpenseCard: View {
    let icon: String
    let title: String
    let subCategory: String
    let amount: Double
    let date: String
    var color: Color = .blue
    var colorLight: Color = .white
    /// Shows a "not synced yet" clock when this entry is still waiting in the outbox.
    var pendingID: UUID?
    
    var body: some View {
        HStack() {
            SymbolIcon(name: icon, boxSize: 44, glyphSize: 22)
                .foregroundStyle(color)
                .background(colorLight)
                .cornerRadius(12)
            
            VStack(alignment: .leading) {
                HStack(spacing: 4) {
                    Text(title)
                        .fontWeight(.semibold)
                    if let pendingID { PendingSyncBadge(id: pendingID) }
                }
                Text(subCategory)
                    .font(.subheadline)
            }
            
            Spacer()
            
            VStack(alignment: .trailing) {
                Text(Money.rupiah(amount))
                    .fontWeight(.bold)
                Text(date)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct CategoryCard: View {
    let icon: String
    let title: String
    let remaining: Double
    let budget: Double
    var color: Color = .blue
    var colorLight: Color = .white
    
    var used: Double {
        budget - remaining
    }
    
    var body: some View {
        VStack() {
            HStack(alignment: .top) {
                HStack() {
                    Image(systemName: icon)
                        .font(.system(size: 18))
                    Text(title)
                        .font(.title3)
                        .fontWeight(.semibold)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                VStack(alignment: .trailing){
                    Text(remaining < 0 ? "Over budget" : "Remaining")
                        .font(.caption)
                        .foregroundColor(.gray)
                    Text(Money.rupiah(remaining))
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(remaining < 0 ? .red : .primary)
                        .accessibilityIdentifier("\(title.lowercased())Remaining")
                }

            }
            ProgressBar(
                value: used,
                total: budget,
                foregroundColor: remaining < 0 ? .red : color,
                backgroundColor: colorLight
            )
            
            HStack {
                Spacer()
                Text("out of \(Money.rupiah(budget))")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
        }
        .padding()
        .foregroundColor(color)
        .background(.cardBackground)
        .cornerRadius(12)
    }
}

/// Same card style as Needs/Wants, without a progress bar: saving has no target.
struct SavedInsteadCard: View {
    let amount: Double
    var color: Color = .savings

    var body: some View {
        HStack(alignment: .top) {
            HStack() {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 18))
                Text("Saved Instead")
                    .font(.title3)
                    .fontWeight(.semibold)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
            }

            Spacer()

            VStack(alignment: .trailing) {
                Text("This month")
                    .font(.caption)
                    .foregroundColor(.gray)
                Text(Money.rupiah(amount))
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
                    .accessibilityIdentifier("savedThisMonth")
            }
        }
        .padding()
        .foregroundColor(color)
        .background(.cardBackground)
        .cornerRadius(12)
    }
}

struct ProgressBar: View {
    let value: Double
    let total: Double
    var height: CGFloat = 10
    var foregroundColor: Color = .blue
    var backgroundColor: Color = .gray.opacity(0.2)
    
    // Clamps the progress ratio between 0.0 and 1.0 to prevent overflow
    private var progressRatio: CGFloat {
        guard total > 0 else { return 0 }
        return min(max(CGFloat(value / total), 0), 1.0)
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // Background Track
                Capsule()
                    .fill(backgroundColor)
                
                // Active Progress. A capsule narrower than it is tall loses its rounded ends,
                // so any progress above zero is drawn at least as a full circle.
                if progressRatio > 0 {
                    Capsule()
                        .fill(foregroundColor)
                        .frame(width: max(geometry.size.width * progressRatio, height))
                }
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: value)
    }
}

#Preview {
    DemoPreview { PlanView() }
}
