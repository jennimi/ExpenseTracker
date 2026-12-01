//
//  SymbolPickerView.swift
//  Kira
//
//  Searchable grid of SF Symbols. Tap one to pick it; the view then dismisses.
//  Works pushed onto a NavigationStack or presented in a sheet (wrap it in a NavigationStack).
//

import SwiftUI

struct SymbolPickerView: View {
    /// Selected symbol name. An empty string means nothing picked yet.
    @Binding var selection: String

    /// Turn off when pushed, so it shows the Back button only.
    var showsCancelButton = true
    var tint: Color = .accentPurple

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private let columns = [GridItem(.adaptive(minimum: 56), spacing: 12)]

    private var groups: [SymbolGroup] { SymbolCatalog.search(query) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                ForEach(groups) { group in
                    Text(group.name)
                        .font(.headline)
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(group.symbols, id: \.self) { symbol in
                            tile(symbol)
                        }
                    }
                }

                if groups.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .padding()
        }
        .navigationTitle("Choose Icon")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search icons")
        .toolbar {
            if showsCancelButton {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func tile(_ symbol: String) -> some View {
        let isSelected = selection == symbol
        return Button {
            selection = symbol
            dismiss()
        } label: {
            SymbolIcon(name: symbol, boxSize: 56, glyphSize: 26)
                .foregroundStyle(isSelected ? tint : .primary)
                .background(isSelected ? tint.opacity(0.15) : Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(isSelected ? tint : .clear, lineWidth: 2)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(symbol.replacingOccurrences(of: ".", with: " "))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    NavigationStack {
        SymbolPickerView(selection: .constant("cart.fill"))
    }
}
