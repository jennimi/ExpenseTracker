//
//  ChatView.swift
//  Kira
//
//  Ask Kira about your month. Answers come from Gemini, using this month's numbers.
//

import SwiftUI

struct ChatView: View {
    @State private var viewModel = ChatViewModel()
    @FocusState private var inputFocused: Bool

    private let suggestions = [
        "How am I doing this month?",
        "Where did most of my money go?",
        "Can I afford a Rp 300.000 dinner?"
    ]

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isConfigured {
                    conversation
                } else {
                    ContentUnavailableView(
                        "Chat not configured",
                        systemImage: "key",
                        description: Text("Set the API key in Core/GeminiConfig.swift.")
                    )
                }
            }
            .background(.backgroundGray)
            .navigationTitle("Chat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !viewModel.messages.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Button("New chat", systemImage: "square.and.pencil") { viewModel.clear() }
                    }
                }
            }
        }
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
                            bubble(message).id(message.id)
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
            Text("Ask me about your budget and spending. I can see this month's numbers.")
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

#Preview {
    DemoPreview { ChatView() }
}
