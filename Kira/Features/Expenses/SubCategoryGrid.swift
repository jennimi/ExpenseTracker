//
//  SubCategoryGrid.swift
//  Kira
//
//  Tap-to-pick grid of subcategories (icon + name), with a "New" tile at the end.
//  Long-press a tile to edit it.
//

import SwiftUI

struct SubCategoryGrid: View {
    let subCategories: [SubCategory]
    @Binding var selection: UUID?
    var tint: Color = .accentPurple
    let onAddNew: () -> Void
    /// When set, long-pressing a tile offers "Edit".
    var onEdit: ((SubCategory) -> Void)?

    private let columns = [GridItem(.adaptive(minimum: 72), spacing: 12)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(subCategories, id: \.id) { subCategory in
                tile(
                    icon: subCategory.icon,
                    name: subCategory.name,
                    isSelected: selection == subCategory.id
                ) {
                    selection = subCategory.id
                }
                .contextMenu {
                    if let onEdit {
                        Button("Edit \(subCategory.name)", systemImage: "pencil") { onEdit(subCategory) }
                    }
                }
            }

            tile(icon: "plus", name: "New", isSelected: false, isDashed: true, action: onAddNew)
                .accessibilityLabel("Add new subcategory")
        }
        .padding(.vertical, 4)
    }

    private func tile(
        icon: String,
        name: String,
        isSelected: Bool,
        isDashed: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                SymbolIcon(name: icon, boxSize: 52, glyphSize: 24)
                    .foregroundStyle(isSelected ? .white : tint)
                    .background(isSelected ? tint : tint.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(tint, style: StrokeStyle(lineWidth: isDashed ? 1.5 : 0, dash: [4]))
                    )

                Text(name)
                    .font(.caption)
                    .foregroundStyle(isSelected ? tint : .primary)
                    .fontWeight(isSelected ? .semibold : .regular)
                    // Always reserve two lines so one-line and two-line names give equal tile heights.
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .top)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

#Preview {
    SubCategoryGrid(
        subCategories: [
            SubCategory(id: UUID(), kind: .want, name: "Dining Out", icon: "fork.knife"),
            SubCategory(id: UUID(), kind: .want, name: "Shopping", icon: "bag.fill")
        ],
        selection: .constant(nil),
        onAddNew: {}
    )
    .padding()
}
