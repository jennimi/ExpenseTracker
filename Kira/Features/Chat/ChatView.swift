//
//  ChatView.swift
//  Kira
//
//  Talk money with Kira. It runs on the phone and sees this month's numbers.
//

import SwiftUI

struct ChatView: View {
    @State private var viewModel = ChatViewModel()
    @FocusState private var inputFocused: Bool
    @State private var showingMemory = false

    private let suggestions = [
        "How am I doing this month?",
        "Where did most of my money go?",
        "I want to buy something. Talk me through it."
    ]

    var body: some View {
        NavigationStack {
            Group {
                switch viewModel.availability {
                case .ready:
                    conversation
                case nil:
                    ProgressView()
                case .needsDownload:
                    setup(downloading: false, fraction: nil)
                case .downloading(let fraction):
                    setup(downloading: true, fraction: fraction)
                case .unavailable(let reason):
                    ContentUnavailableView("Kira can't chat here", systemImage: "iphone.slash", description: Text(reason))
                }
            }
            .task { await viewModel.checkAvailability() }
            .background(.backgroundGray)
            .navigationTitle("Chat")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingMemory) { MemorySheet(memory: $viewModel.memory) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Memory", systemImage: "brain") {
                        // It can also be edited from Profile.
                        viewModel.memory = KiraMemory.notes
                        showingMemory = true
                    }
                        .accessibilityIdentifier("chatMemoryButton")
                }
                if !viewModel.messages.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Button("New chat", systemImage: "square.and.pencil") { viewModel.clear() }
                    }
                }
            }
        }
    }

    /// First run: Kira's model has to be downloaded once.
    private func setup(downloading: Bool, fraction: Double?) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 44))
                .foregroundStyle(.accentPurple)
            Text("Get Kira's brain").font(.title2).fontWeight(.bold)
            Text("Kira thinks right on your phone, so nothing about your money leaves it. That needs a one-time download of about 1 GB. Wi-Fi is best.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            if downloading {
                ProgressView(value: fraction)
                    .tint(.accentPurple)
                    .accessibilityIdentifier("downloadProgress")
                if let fraction { Text("\(Int(fraction * 100))%").font(.footnote).foregroundStyle(.secondary) }
            } else {
                Button("Download") { Task { await viewModel.downloadModel() } }
                    .buttonStyle(.borderedProminent)
                    .tint(.accentPurple)
                    .accessibilityIdentifier("downloadModel")
            }
            if let error = viewModel.errorMessage {
                Text(error).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
            }
        }
        .padding(32)
    }

    private var conversation: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if viewModel.messages.isEmpty {
                            welcome
                        }
                        ForEach(viewModel.messages) { message in
                            VStack(alignment: .leading, spacing: 8) {
                                bubble(message)
                                if let proposal = message.proposal {
                                    ProposalCard(proposal: proposal, messageID: message.id, viewModel: viewModel)
                                }
                            }
                            .id(message.id)
                        }
                        if viewModel.isSending {
                            ProgressView().padding(.leading, 8).id("typing")
                        }
                        if let error = viewModel.errorMessage {
                            errorRow(error).id("error")
                        }
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: viewModel.messages.count) { scrollToEnd(proxy) }
                .onChange(of: viewModel.isSending) { scrollToEnd(proxy) }
                .onChange(of: viewModel.errorMessage) { scrollToEnd(proxy) }
            }
            inputBar
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        withAnimation {
            if viewModel.errorMessage != nil { proxy.scrollTo("error", anchor: .bottom) }
            else if viewModel.isSending { proxy.scrollTo("typing", anchor: .bottom) }
            else if let last = viewModel.messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Hi, I'm Kira")
                .font(.title2).fontWeight(.bold)
            Text("Ask about your budget, or tell me what you're thinking of buying and we'll talk it through.")
                .foregroundStyle(.secondary)
            ForEach(suggestions, id: \.self) { suggestion in
                Button(suggestion) {
                    viewModel.draft = suggestion
                    Task { await viewModel.send() }
                }
                .buttonStyle(.bordered)
                .tint(.accentPurple)
            }
        }
        .padding(.top, 8)
    }

    private func bubble(_ message: ChatMessage) -> some View {
        let isUser = message.role == .user
        return HStack {
            if isUser { Spacer(minLength: 48) }
            Text(message.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .foregroundStyle(isUser ? Color.white : Color.primary)
                .background(isUser ? Color.accentPurple : Color.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .textSelection(.enabled)
            if !isUser { Spacer(minLength: 48) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(isUser ? "userMessage" : "kiraMessage")
    }

    private func errorRow(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(error)
                .font(.footnote)
                .foregroundStyle(.red)
            Button("Try again") { Task { await viewModel.retry() } }
                .font(.footnote.weight(.semibold))
        }
        .accessibilityIdentifier("chatError")
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask Kira…", text: $viewModel.draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($inputFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .accessibilityIdentifier("chatInput")
            Button {
                Task { await viewModel.send() }
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 36))
            }
            .tint(.accentPurple)
            .disabled(!viewModel.canSend)
            .accessibilityLabel("Send")
            .accessibilityIdentifier("chatSendButton")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}

/// The few things Kira should remember between chats.
struct MemorySheet: View {
    @Binding var memory: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $memory)
                        .frame(minHeight: 160)
                        .accessibilityIdentifier("memoryEditor")
                } footer: {
                    Text("Things you want Kira to keep in mind, like a savings goal or a rule you set yourself. Kira doesn't keep past chats, only these notes (\(memory.count)/\(KiraMemory.limit)).")
                }
            }
            .navigationTitle("Memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onChange(of: memory) { if memory.count > KiraMemory.limit { memory = String(memory.prefix(KiraMemory.limit)) } }
        }
        .presentationDetents([.medium])
    }
}

#Preview {
    DemoPreview { ChatView() }
}
