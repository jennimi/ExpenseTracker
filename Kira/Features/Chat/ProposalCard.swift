//
//  ProposalCard.swift
//  Kira
//
//  The "save this?" card under one of Kira's replies. The fields can be fixed before saving,
//  and nothing is written until the button is tapped.
//

import SwiftUI

struct ProposalCard: View {
    let messageID: UUID
    let viewModel: ChatViewModel

    @State private var kind: ChatProposal.Kind
    @State private var title: String
    @State private var amountText: String
    @State private var subCategoryID: UUID?
    @State private var saveError: String?
    @State private var isSaving = false

    init(proposal: ChatProposal, messageID: UUID, viewModel: ChatViewModel) {
        self.messageID = messageID
        self.viewModel = viewModel
        _kind = State(initialValue: proposal.kind)
        _title = State(initialValue: proposal.title)
        _amountText = State(initialValue: String(proposal.amount))
        _subCategoryID = State(initialValue: viewModel.subCategoryID(for: proposal))
    }

    private var amount: Int? { Int(amountText.filter(\.isNumber)).flatMap { $0 > 0 ? $0 : nil } }
    private var isSaved: Bool { viewModel.savedMessageIDs.contains(messageID) }
    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && amount != nil && subCategoryID != nil && !isSaving
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Type", selection: $kind) {
                Text("Expense").tag(ChatProposal.Kind.expense)
                Text("Saved instead").tag(ChatProposal.Kind.saveInstead)
            }
            .pickerStyle(.segmented)
            .disabled(isSaved)

            TextField("Title", text: $title)
                .font(.headline)
                .disabled(isSaved)
                .accessibilityIdentifier("proposalTitle")

            HStack {
                Text("Rp").foregroundStyle(.secondary)
                TextField("Amount", text: $amountText)
                    .keyboardType(.numberPad)
                    .disabled(isSaved)
                    .accessibilityIdentifier("proposalAmount")
                Spacer()
                if let amount { Text(Money.rupiah(amount)).font(.footnote).foregroundStyle(.secondary) }
            }

            Picker("Category", selection: $subCategoryID) {
                ForEach(viewModel.subCategories) { sub in
                    Text("\(sub.name) · \(sub.kind.displayName)").tag(Optional(sub.id))
                }
            }
            .disabled(isSaved)

            if let saveError {
                Text(saveError).font(.footnote).foregroundStyle(.red)
            }

            if isSaved {
                Label(kind == .expense ? "Expense saved" : "Saved instead", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.accentPurple)
                    .accessibilityIdentifier("proposalSaved")
            } else {
                Button {
                    save()
                } label: {
                    Text(kind == .expense ? "Save expense" : "Save as saved instead")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.accentPurple)
                .disabled(!canSave)
                .accessibilityIdentifier("proposalSave")
            }
        }
        .padding(14)
        .background(Color.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.accentPurple.opacity(0.35)))
        .padding(.trailing, 48)
    }

    private func save() {
        guard let amount, let subCategoryID else { return }
        isSaving = true
        saveError = nil
        let proposal = ChatProposal(kind: kind, title: title, amount: amount, subcategory: "")
        Task {
            saveError = await viewModel.save(proposal, subCategoryID: subCategoryID, from: messageID)
            isSaving = false
        }
    }
}
