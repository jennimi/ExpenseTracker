//
//  ManageSubCategoriesView.swift
//  Kira
//
//  Opened from Profile. Tap a subcategory to edit it, swipe to delete, + to add.
//

import SwiftUI

struct ManageSubCategoriesView: View {
    @State private var viewModel = ManageSubCategoriesViewModel()
    @State private var editing: SubCategory?
    @State private var addingKind: CategoryKind?
    @State private var confirmingDelete: SubCategory?
    @State private var movingFrom: SubCategory?

    /// Called after anything changes, so other screens can refresh.
    var onChanged: () async -> Void = {}

    var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .listRowBackground(Color.clear)
            }

            ForEach(CategoryKind.allCases, id: \.self) { kind in
                section(kind)
            }
        }
        .scrollContentBackground(.hidden)
        .background(.backgroundGray)
        .navigationTitle("Subcategories")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                ForEach(CategoryKind.allCases, id: \.self) { kind in
                    Button("New in \(kind.displayName)") { addingKind = kind }
                }
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel("Add subcategory")
            .accessibilityIdentifier("addSubCategoryButton")
        }
        .task { await viewModel.load() }
        .refreshable { await viewModel.load() }
        .sheet(item: $editing) { subCategory in
            NavigationStack {
                SubCategoryEditorView(editing: subCategory) { _ in changed() }
            }
        }
        .sheet(item: $addingKind) { kind in
            NavigationStack {
                SubCategoryEditorView(kind: kind) { _ in changed() }
            }
        }
        .sheet(item: $movingFrom) { subCategory in
            MoveEntriesSheet(
                subCategory: subCategory,
                count: viewModel.usageCount(of: subCategory),
                targets: viewModel.moveTargets(for: subCategory)
            ) { target in
                if await viewModel.delete(subCategory, movingEntriesTo: target) { await onChanged() }
            }
        }
        .confirmationDialog(
            "Delete \"\(confirmingDelete?.name ?? "")\"?",
            isPresented: Binding(get: { confirmingDelete != nil }, set: { if !$0 { confirmingDelete = nil } }),
            titleVisibility: .visible,
            presenting: confirmingDelete
        ) { subCategory in
            Button("Delete", role: .destructive) {
                Task {
                    if await viewModel.delete(subCategory) { await onChanged() }
                }
            }
        } message: { _ in
            Text("No entries use it, so nothing else changes.")
        }
    }

    private func section(_ kind: CategoryKind) -> some View {
        let tint: Color = kind == .need ? .needs : .wants
        let light: Color = kind == .need ? .needsLight : .wantsLight
        let items = viewModel.subCategories(of: kind)

        return Section {
            if viewModel.isLoading && viewModel.subCategories.isEmpty {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: 12) {
                        SymbolIcon(name: "square.fill", boxSize: 40, glyphSize: 20)
                            .background(light)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        Text("Subcategory name")
                        Spacer()
                        Text("0 entries")
                    }
                    .loadingPlaceholder(true)
                }
            }
            ForEach(items) { subCategory in
                Button {
                    editing = subCategory
                } label: {
                    HStack(spacing: 12) {
                        SymbolIcon(name: subCategory.icon, boxSize: 40, glyphSize: 20)
                            .foregroundStyle(tint)
                            .background(light)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        Text(subCategory.name)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(usageText(viewModel.usageCount(of: subCategory)))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("subCategoryRow-\(subCategory.name)")
                .swipeActions {
                    Button("Delete", role: .destructive) { requestDelete(subCategory) }
                }
                .contextMenu {
                    Button("Edit", systemImage: "pencil") { editing = subCategory }
                    Button("Delete", systemImage: "trash", role: .destructive) { requestDelete(subCategory) }
                }
            }

            if items.isEmpty && !viewModel.isLoading {
                Text("No \(kind.displayName.lowercased()) subcategories yet.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(kind.displayName)
                .font(.title3.weight(.bold))
                .foregroundStyle(tint)
                .textCase(nil)
        }
    }

    private func requestDelete(_ subCategory: SubCategory) {
        if viewModel.usageCount(of: subCategory) > 0 {
            movingFrom = subCategory
        } else {
            confirmingDelete = subCategory
        }
    }

    private func usageText(_ count: Int) -> String {
        count == 1 ? "1 entry" : "\(count) entries"
    }

    private func changed() {
        Task {
            await viewModel.load()
            await onChanged()
        }
    }
}

extension CategoryKind: Identifiable {
    var id: String { rawValue }
}

/// Deleting a subcategory that's in use: pick where its entries go.
private struct MoveEntriesSheet: View {
    let subCategory: SubCategory
    let count: Int
    let targets: [SubCategory]
    let onConfirm: (SubCategory) async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selection: UUID?
    @State private var isWorking = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if targets.isEmpty {
                        Text("Add another subcategory first, so these entries have somewhere to go.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(targets) { target in
                        Button {
                            selection = target.id
                        } label: {
                            HStack {
                                Label(target.name, systemImage: target.icon)
                                    .foregroundStyle(target.kind == .need ? .needs : .wants)
                                Text(target.kind.displayName)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if selection == target.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.accentPurple)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selection == target.id ? .isSelected : [])
                    }
                } header: {
                    Text("Move \(count == 1 ? "its entry" : "its \(count) entries") to")
                } footer: {
                    Text("\"\(subCategory.name)\" is used by \(count == 1 ? "1 entry" : "\(count) entries"). They'll move to the subcategory you pick, then \"\(subCategory.name)\" is deleted.")
                }
            }
            .navigationTitle("Delete \(subCategory.name)")
            .navigationBarTitleDisplayMode(.inline)
            .disabled(isWorking)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isWorking {
                        ProgressView()
                    } else {
                        Button("Move & Delete", role: .destructive) {
                            guard let target = targets.first(where: { $0.id == selection }) else { return }
                            isWorking = true
                            Task {
                                await onConfirm(target)
                                isWorking = false
                                dismiss()
                            }
                        }
                        .fontWeight(.semibold)
                        .tint(.red)
                        .disabled(selection == nil)
                    }
                }
            }
            .onAppear {
                // The same kind is listed first; start there.
                if selection == nil { selection = targets.first?.id }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    DemoPreview {
        NavigationStack { ManageSubCategoriesView() }
    }
}
