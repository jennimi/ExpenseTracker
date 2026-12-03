//
//  AddExpenseView.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 22/10/26.
//

import SwiftUI

struct AddExpenseView: View {
    @Environment(\.dismiss) var dismiss
    @State private var viewModel: AddExpenseViewModel
    @State private var showNewSubCategory = false
    @State private var editingSubCategory: SubCategory?
    @State private var confirmDelete = false

    /// Called after a successful save or delete so the caller can refresh its data.
    var onSaved: () async -> Void

    /// Pass `editing` to edit or delete an existing entry instead of adding one.
    init(editing: Entry? = nil, defaultDate: Date = Date(), onSaved: @escaping () async -> Void = {}) {
        _viewModel = State(initialValue: AddExpenseViewModel(editing: editing, defaultDate: defaultDate))
        self.onSaved = onSaved
    }

    private var kindTint: Color {
        viewModel.selectedCategoryKind == .need ? .needs : .wants
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $viewModel.title)
                        .accessibilityIdentifier("titleField")
                    
                    TextField("Amount (Rp)", value: $viewModel.amount, format: .number)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("amountField")
                    
                    DatePicker("Date", selection: $viewModel.date, displayedComponents: .date)
                    
                    Toggle("Saved instead", isOn: $viewModel.isSavedInstead)
                        .tint(.savings)
                } header: {
                    Text("Details")
                } footer: {
                    Text("Turn on for something you chose not to buy. It counts toward Saved Instead, not your spending.")
                }
                
                Section("Category") {
                    Picker("Category Type", selection: $viewModel.selectedCategoryKind) {
                        ForEach(CategoryKind.allCases, id: \.self) { kind in
                            Text(kind.displayName).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    
                    if viewModel.isLoadingSubcategories {
                        SubCategoryGrid(
                            subCategories: (0..<5).map { _ in
                                SubCategory(id: UUID(), kind: viewModel.selectedCategoryKind, name: "Loading", icon: "square.fill")
                            },
                            selection: .constant(nil),
                            tint: .secondary,
                            onAddNew: {}
                        )
                        .loadingPlaceholder(true)
                    } else {
                        SubCategoryGrid(
                            subCategories: viewModel.subcategories,
                            selection: $viewModel.selectedSubcategoryId,
                            tint: kindTint,
                            onAddNew: { showNewSubCategory = true },
                            onEdit: { editingSubCategory = $0 }
                        )
                    }
                }
                
                Section("Additional Info") {
                    TextField("Note", text: $viewModel.note, axis: .vertical)
                        .lineLimit(3...10)
                }

                if viewModel.isEditing {
                    Section {
                        Button("Delete", role: .destructive) {
                            confirmDelete = true
                        }
                        .frame(maxWidth: .infinity)
                        .disabled(viewModel.isSaving)
                    }
                }
            }
            .keyboardDoneButton()
            .navigationTitle(viewModel.isEditing ? "Edit Expense" : "Add Expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.isSaving {
                        ProgressView()
                    } else {
                        Button(viewModel.isEditing ? "Save" : "Add") {
                            Task {
                                if await viewModel.save() {
                                    dismiss()
                                    await onSaved()
                                }
                            }
                        }
                        .fontWeight(.semibold)
                        // Filled purple with white text when tappable; the system greys it out when disabled.
                        .buttonStyle(.borderedProminent)
                        .tint(.accentPurple)
                        .disabled(!viewModel.isValid)
                        .accessibilityLabel(viewModel.isEditing ? "Save Expense" : "Add Expense")
                        .accessibilityIdentifier("saveExpenseButton")
                    }
                }
            }
            .confirmationDialog("Delete \"\(viewModel.title)\"?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    Task {
                        if await viewModel.deleteOriginal() {
                            dismiss()
                            await onSaved()
                        }
                    }
                }
            }
            .task {
                await viewModel.loadSubcategories()
            }
            .onChange(of: viewModel.selectedCategoryKind) {
                viewModel.selectFirstSubcategory()
            }
            .sheet(isPresented: $showNewSubCategory) {
                NavigationStack {
                    SubCategoryEditorView(kind: viewModel.selectedCategoryKind) { created in
                        viewModel.didCreate(created)
                    }
                }
            }
            .sheet(item: $editingSubCategory) { subCategory in
                NavigationStack {
                    SubCategoryEditorView(editing: subCategory) { updated in
                        viewModel.didUpdate(updated)
                    }
                }
            }
            .alert("Error", isPresented: $viewModel.showError) {
                Button("OK") { viewModel.showError = false }
            } message: {
                Text(viewModel.errorMessage)
            }
        }
    }
}

#Preview {
    DemoPreview { AddExpenseView() }
}
