//
//  BudgetEditorView.swift
//  Kira
//
//  Opened from the pencil on the balance card.
//

import SwiftUI

struct BudgetEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: BudgetEditorViewModel
    let onSaved: () async -> Void

    init(month: Date, onSaved: @escaping () async -> Void = {}) {
        _viewModel = State(initialValue: BudgetEditorViewModel(month: month))
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    amountRow("Needs", icon: "list.bullet.clipboard.fill", color: .needs, value: $viewModel.needs, id: "needsBudgetField")
                        .loadingPlaceholder(viewModel.isLoading)
                    amountRow("Wants", icon: "cart.fill", color: .wants, value: $viewModel.wants, id: "wantsBudgetField")
                        .loadingPlaceholder(viewModel.isLoading)
                } header: {
                    Text(Month.title(viewModel.month))
                } footer: {
                    if let copiedFrom = viewModel.copiedFrom {
                        Text("Copied from \(Month.title(copiedFrom)). Change the amounts or save as they are.")
                    }
                }

                Section {
                    HStack {
                        Text("Spendable this month")
                        Spacer()
                        Text(Money.rupiah(viewModel.total))
                            .fontWeight(.bold)
                            .accessibilityIdentifier("budgetTotal")
                    }
                } footer: {
                    Text("Your balance is Needs plus Wants. Set your savings aside before this.")
                }

                if let errorMessage = viewModel.errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .keyboardDoneButton()
            .disabled(viewModel.isLoading)
            .navigationTitle(viewModel.existing == nil ? "Set Budget" : "Edit Budget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.isSaving {
                        ProgressView()
                    } else {
                        Button("Save") {
                            Task {
                                if await viewModel.save() {
                                    dismiss()
                                    await onSaved()
                                }
                            }
                        }
                        .fontWeight(.semibold)
                        .buttonStyle(.borderedProminent)
                        .tint(.accentPurple)
                        .disabled(!viewModel.isValid)
                        .accessibilityIdentifier("saveBudgetButton")
                    }
                }
            }
            .task { await viewModel.load() }
        }
    }

    private func amountRow(_ title: String, icon: String, color: Color, value: Binding<Int?>, id: String) -> some View {
        HStack {
            Label(title, systemImage: icon)
                .foregroundStyle(color)
            Spacer()
            TextField("Rp 0", value: value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .fontWeight(.semibold)
                .accessibilityIdentifier(id)
        }
    }
}

#Preview {
    DemoPreview { BudgetEditorView(month: Date()) }
}
