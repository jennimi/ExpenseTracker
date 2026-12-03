//
//  SubCategoryEditorView.swift
//  Kira
//
//  Create or edit a subcategory: name, Needs/Wants, and an icon. Present inside a NavigationStack.
//

import SwiftUI

struct SubCategoryEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: SubCategoryEditorViewModel

    /// Called with the subcategory after it is saved.
    let onSaved: (SubCategory) -> Void

    /// Creates a new subcategory, starting on `kind`.
    init(kind: CategoryKind, onSaved: @escaping (SubCategory) -> Void) {
        _viewModel = State(initialValue: SubCategoryEditorViewModel(kind: kind))
        self.onSaved = onSaved
    }

    /// Edits an existing subcategory.
    init(editing subCategory: SubCategory, onSaved: @escaping (SubCategory) -> Void) {
        _viewModel = State(initialValue: SubCategoryEditorViewModel(editing: subCategory))
        self.onSaved = onSaved
    }

    private var tint: Color { viewModel.kind == .need ? .needs : .wants }

    var body: some View {
        Form {
            Section {
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        SymbolIcon(name: viewModel.icon.isEmpty ? "questionmark" : viewModel.icon, boxSize: 64, glyphSize: 30)
                            .foregroundStyle(tint)
                            .background(tint.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        Text(viewModel.name.isEmpty ? "Subcategory" : viewModel.name)
                            .font(.headline)
                            .foregroundStyle(viewModel.name.isEmpty ? .secondary : .primary)
                    }
                    Spacer()
                }
                .accessibilityHidden(true)
            }
            .listRowBackground(Color.clear)

            Section {
                TextField("Name", text: $viewModel.name)
                    .accessibilityIdentifier("subCategoryNameField")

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
            } footer: {
                if viewModel.changesKind {
                    Text("Past entries in this subcategory will count toward \(viewModel.kind.displayName) instead.")
                }
            }

            if let errorMessage = viewModel.errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(viewModel.isEditing ? "Edit Subcategory" : "New Subcategory")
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
                            if let saved = await viewModel.save() {
                                onSaved(saved)
                                dismiss()
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(!viewModel.isValid || !viewModel.hasChanges)
                    .accessibilityIdentifier("saveSubCategoryButton")
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        SubCategoryEditorView(kind: .want) { _ in }
    }
}
