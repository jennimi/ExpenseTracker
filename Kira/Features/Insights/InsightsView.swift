//
//  InsightsView.swift
//  Kira
//

import Charts
import SwiftUI

struct InsightsView: View {
    @State private var viewModel = InsightsViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header

                    SyncStatusBanner()

                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }

                    Group {
                        heroCard

                        Text("Category Expenses")
                            .font(.title2)
                            .fontWeight(.bold)
                            .padding(.bottom, -8)

                        kindCard(.need)
                        kindCard(.want)
                        savedCard
                    }
                    .loadingPlaceholder(!viewModel.hasLoaded)
                }
                .padding()
            }
            .background(.backgroundGray)
            .refreshable { await viewModel.load() }
            .reloadOnSync { await viewModel.load() }
        }
        // Reload whenever the tab is shown, so new expenses from Plan appear.
        .onAppear { Task { await viewModel.load() } }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Insights")
                .font(.largeTitle)
                .fontWeight(.bold)
            Spacer()
            Menu {
                ForEach(0..<12, id: \.self) { back in
                    let month = Month.adding(-back, to: Date())
                    Button(Month.title(month)) { viewModel.show(month) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(Month.title(viewModel.month))
                        .fontWeight(.semibold)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.footnote.weight(.bold))
                }
                .foregroundStyle(.accentPurple)
            }
            .accessibilityIdentifier("monthMenu")
        }
    }

    // MARK: - Hero

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("In \(viewModel.month.formatted(.dateTime.month(.wide)))...")
                .font(.callout)
            Text(viewModel.headline)
                .font(.title2)
                .fontWeight(.bold)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 0) {
                heroStat(icon: "arrow.up", title: "Budget",
                         amount: viewModel.budget?.total_amount ?? 0, id: "insightsBudget")
                    .padding(.trailing, 12)
                Divider().frame(height: 36).overlay(.white.opacity(0.6))
                heroStat(icon: "arrow.down", title: "Spent",
                         amount: viewModel.totalSpent, id: "insightsTotal")
                    .padding(.leading, 16)
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [.accentPurple, .accentDarkPurple],
                           startPoint: .top, endPoint: .bottom)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func heroStat(icon: String, title: String, amount: Int, id: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(.accentPurple)
                .frame(width: 38, height: 38)
                .background(.white, in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.caption)
                Text(Money.rupiah(amount))
                    .fontWeight(.semibold)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .accessibilityIdentifier(id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Needs / Wants

    private func kindCard(_ kind: CategoryKind) -> some View {
        let color: Color = kind == .need ? .needs : .wants
        let shares = viewModel.shares(for: kind)
        let spent = viewModel.spent(kind)
        let budgeted = viewModel.budgeted(kind)

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(kind == .need ? "Needs" : "Wants",
                      systemImage: kind == .need ? "list.bullet.clipboard.fill" : "cart.fill")
                    .font(.title3)
                    .fontWeight(.bold)
                    .foregroundStyle(color)
                Spacer()
                if let budgeted {
                    budgetStatus(spent: spent, budgeted: budgeted)
                }
            }

            if shares.isEmpty {
                Text("Nothing spent yet.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else {
                HStack(spacing: 24) {
                    Chart(Array(shares.enumerated()), id: \.element.id) { index, share in
                        SectorMark(angle: .value("Amount", share.amount))
                            .foregroundStyle(color.opacity(fade(index, of: shares.count)))
                    }
                    .frame(width: 130, height: 130)

                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(shares.enumerated()), id: \.element.id) { index, share in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(color.opacity(fade(index, of: shares.count)))
                                    .frame(width: 10, height: 10)
                                Text("\(share.name) - \(Int((share.share * 100).rounded()))%")
                                    .font(.footnote)
                                    .lineLimit(2)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    Spacer(minLength: 0)
                }

                HStack {
                    Spacer()
                    Text(Money.rupiah(spent))
                        .font(.title3)
                        .fontWeight(.semibold)
                    if let budgeted {
                        Text("/ \(Money.rupiah(budgeted))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
        }
        .padding()
        .background(.cardBackground)
        .cornerRadius(16)
    }

    private func fade(_ index: Int, of count: Int) -> Double {
        count > 1 ? 1 - 0.65 * Double(index) / Double(count - 1) : 1
    }

    private func budgetStatus(spent: Int, budgeted: Int) -> some View {
        let over = spent > budgeted
        return HStack(spacing: 6) {
            Text(over ? "Over Budget" : "You were on Budget!")
                .font(.subheadline)
            Image(systemName: over ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .font(.title3)
        }
        .foregroundStyle(over ? Color.red : Color.green)
    }

    // MARK: - Saved instead

    private var savedCard: some View {
        HStack(alignment: .top) {
            Label("Saved Instead", systemImage: "leaf.fill")
                .font(.title3)
                .fontWeight(.bold)
                .foregroundStyle(.savings)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Money.rupiah(viewModel.savedThisMonth))
                    .font(.title3)
                    .fontWeight(.semibold)
                Text("\(Money.rupiah(viewModel.savedAllTime)) all time")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.cardBackground)
        .cornerRadius(16)
    }
}

#Preview {
    DemoPreview { InsightsView() }
}
