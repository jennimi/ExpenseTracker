//
//  NewSubCategoryView.swift
//  Kira
//
//  Create a subcategory: name, Needs/Wants, and an icon. Present inside a NavigationStack.
//

import SwiftUI

struct NewSubCategoryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: NewSubCategoryViewModel

    /// Called with the new subcategory after it is saved.
    let onCreated: (SubCategory) -> Void

    init(kind: CategoryKind, onCreated: @escaping (SubCategory) -> Void) {
        _viewModel = State(initialValue: NewSubCategoryViewModel(kind: kind))
        self.onCreated = onCreated
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $viewModel.name)

                Picker("Category Type", selection: $viewModel.kind) {
                    ForEach(CategoryKind.allCases, id: \.self) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }

                NavigationLink {
                    SymbolPickerView(selection: $viewModel.icon, showsCancelButton: false)
                } label: {
                    HStack {
                        Text("Icon")
                        Spacer()
                        if viewModel.icon.isEmpty {
                            Text("Choose")
                                .foregroundStyle(.secondary)
                        } else {
                            Image(systemName: viewModel.icon)
                                .foregroundStyle(.accentPurple)
                        }
                    }
                }
                .accessibilityValue(viewModel.icon.isEmpty ? "Not chosen" : viewModel.icon.replacingOccurrences(of: ".", with: " "))
            }

            if let errorMessage = viewModel.errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("New Subcategory")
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
                            if let created = await viewModel.save() {
                                onCreated(created)
                                dismiss()
                            }
                        }
                    }
                    .disabled(!viewModel.isValid)
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        NewSubCategoryView(kind: .want) { _ in }
    }
}
