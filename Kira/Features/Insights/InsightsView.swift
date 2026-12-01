//
//  InsightsView.swift
//  Kira
//

import Charts
import SwiftUI

struct InsightsView: View {
    @State private var viewModel = InsightsViewModel()

    private var month: Binding<Date> {
        Binding(get: { viewModel.month }, set: { viewModel.show($0) })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading) {
                        Text("Insights")
                            .font(.title)
                            .fontWeight(.bold)
                        MonthSwitcher(month: month)
                    }

                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }

                    if viewModel.hasLoaded && viewModel.totalSpent == 0 {
                        ContentUnavailableView(
                            "No spending in \(viewModel.month.formatted(.dateTime.month(.wide)))",
                            systemImage: "chart.pie",
                            description: Text("Expenses you add will show up here.")
                        )
                        .padding(.vertical, 32)
                    } else {
                        splitCard
                        breakdownCard
                    }

                    savedCard
                }
                .padding()
            }
            .background(.backgroundGray)
            .refreshable { await viewModel.load() }
        }
        // Reload whenever the tab is shown, so new expenses from Plan appear.
        .onAppear { Task { await viewModel.load() } }
    }

    // MARK: - Needs vs Wants

    private var splitCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Spent")
                .font(.callout)
                .foregroundStyle(.secondary)

            HStack(spacing: 20) {
                Chart {
                    SectorMark(angle: .value("Needs", viewModel.needsSpent), innerRadius: .ratio(0.62), angularInset: 2)
                        .foregroundStyle(Color.needs)
                        .cornerRadius(4)
                    SectorMark(angle: .value("Wants", viewModel.wantsSpent), innerRadius: .ratio(0.62), angularInset: 2)
                        .foregroundStyle(Color.wants)
                        .cornerRadius(4)
                }
                .chartBackground { _ in
                    VStack(spacing: 0) {
                        Text(Money.rupiah(viewModel.totalSpent))
                            .font(.caption)
                            .fontWeight(.bold)
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                            .accessibilityIdentifier("insightsTotal")
                        if let used = viewModel.budgetUsed {
                            Text("\(Int((used * 100).rounded()))% of budget")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .frame(width: 140, height: 140)

                VStack(alignment: .leading, spacing: 12) {
                    legendRow("Needs", amount: viewModel.needsSpent, color: .needs)
                    legendRow("Wants", amount: viewModel.wantsSpent, color: .wants)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.white)
        .cornerRadius(12)
    }

    private func legendRow(_ title: String, amount: Int, color: Color) -> some View {
        let share = viewModel.totalSpent > 0 ? Double(amount) / Double(viewModel.totalSpent) : 0
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 10, height: 10)
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text(share.formatted(.percent.precision(.fractionLength(0))))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(Money.rupiah(amount))
                .fontWeight(.bold)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Per subcategory

    private var breakdownCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("By subcategory")
                .font(.title3)
                .fontWeight(.bold)

            ForEach(viewModel.breakdown) { item in
                let color: Color = item.kind == .need ? .needs : .wants
                let colorLight: Color = item.kind == .need ? .needsLight : .wantsLight
                HStack(spacing: 12) {
                    SymbolIcon(name: item.icon, boxSize: 40, glyphSize: 20)
                        .foregroundStyle(color)
                        .background(colorLight)
                        .cornerRadius(10)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.name)
                                .fontWeight(.semibold)
                            Spacer()
                            Text(Money.rupiah(item.amount))
                                .fontWeight(.bold)
                        }
                        ProgressBar(value: item.share, total: 1, height: 6,
                                    foregroundColor: color, backgroundColor: colorLight)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(item.share.formatted(.percent.precision(.fractionLength(0))))
            }
        }
        .padding()
        .background(.white)
        .cornerRadius(12)
    }

    // MARK: - Saved instead

    private var savedCard: some View {
        HStack(alignment: .top) {
            Label("Saved Instead", systemImage: "leaf.fill")
                .font(.title3)
                .fontWeight(.semibold)
                .foregroundStyle(.savings)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Money.rupiah(viewModel.savedThisMonth))
                    .font(.title2)
                    .fontWeight(.bold)
                Text("\(Money.rupiah(viewModel.savedAllTime)) all time")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.white)
        .cornerRadius(12)
    }
}

#Preview {
    DemoPreview { InsightsView() }
}
