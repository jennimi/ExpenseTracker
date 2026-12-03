//
//  ProfileView.swift
//  Kira
//
//  Opened from the avatar on the Plan screen: your name and all-time numbers,
//  subcategories, Kira's memory, appearance, and exporting your data.
//

import SwiftUI

struct ProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = ProfileViewModel()
    @AppStorage(UserProfile.nameKey) private var name = ""
    @AppStorage(UserProfile.appearanceKey) private var appearance: Appearance = .system
    @State private var memory = KiraMemory.notes
    @State private var showingMemory = false
    @State private var isSyncing = false
    #if DEBUG
    @State private var simulateOffline = DemoMode.server?.isOffline ?? false
    #endif

    /// Called when closing, so the Plan screen picks up subcategory changes.
    var onDismiss: () async -> Void = {}

    var body: some View {
        NavigationStack {
            List {
                Section { header }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                Section { statsGrid.loadingPlaceholder(!viewModel.hasLoaded) }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .listRowBackground(Color.clear)
                }

                Section("You") {
                    LabeledContent("Name") {
                        TextField("Your name", text: $name)
                            .multilineTextAlignment(.trailing)
                            .textContentType(.givenName)
                            .accessibilityIdentifier("profileNameField")
                    }
                }

                Section("Budget") {
                    NavigationLink {
                        ManageSubCategoriesView { await viewModel.load() }
                    } label: {
                        LabeledContent {
                            Text("\(viewModel.subCategoryCount)")
                        } label: {
                            Label("Subcategories", systemImage: "square.grid.2x2")
                        }
                    }
                    .accessibilityIdentifier("manageSubCategoriesLink")

                    Button {
                        memory = KiraMemory.notes
                        showingMemory = true
                    } label: {
                        LabeledContent {
                            Text(memory.isEmpty ? "Empty" : "\(memory.count)/\(KiraMemory.limit)")
                        } label: {
                            Label("Kira's Memory", systemImage: "brain")
                                .foregroundStyle(.primary)
                        }
                    }
                }

                syncSection

                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(Appearance.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("appearancePicker")
                }

                Section {
                    if let csv = viewModel.csv {
                        ShareLink(item: csv, preview: SharePreview("Kira expenses.csv", image: Image(systemName: "tablecells"))) {
                            Label("Export as CSV", systemImage: "square.and.arrow.up")
                        }
                        .accessibilityIdentifier("exportCSVButton")
                    } else {
                        Label("Export as CSV", systemImage: "square.and.arrow.up")
                            .foregroundStyle(.secondary)
                    }
                    if let url = viewModel.spreadsheetURL {
                        Link(destination: url) {
                            Label("Open in Google Sheets", systemImage: "arrow.up.right.square")
                        }
                    }
                } header: {
                    Text("Your Data")
                } footer: {
                    Text("Every expense and saved-instead entry, for Numbers, Excel or Sheets.")
                }

                Section {
                    LabeledContent("Version", value: viewModel.appVersion)
                }
            }
            .tint(.accentPurple)
            .scrollContentBackground(.hidden)
            .background(.backgroundGray)
            .keyboardDoneButton()
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("profileDoneButton")
                }
            }
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
            .sheet(isPresented: $showingMemory) {
                MemorySheet(memory: $memory)
            }
            .onChange(of: memory) { KiraMemory.notes = memory }
            .onDisappear { Task { await onDismiss() } }
        }
    }

    // MARK: - Sync

    @ViewBuilder
    private var syncSection: some View {
        if let store = SheetsClient.shared.store {
            Section {
                LabeledContent("Status") {
                    Label(store.isOffline ? "Offline" : "Online", systemImage: store.isOffline ? "wifi.slash" : "checkmark.icloud")
                        .foregroundStyle(store.isOffline ? .orange : .secondary)
                }
                LabeledContent("Waiting to sync", value: store.pendingCount == 0 ? "Nothing" : "\(store.pendingCount)")
                    .accessibilityIdentifier("pendingCountRow")
                if let last = store.lastSyncedAt {
                    LabeledContent("Last synced") {
                        Text(last, format: .relative(presentation: .named))
                    }
                }
                if let error = store.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                Button {
                    isSyncing = true
                    Task {
                        await SyncMonitor.shared.syncNow()
                        await viewModel.load()
                        isSyncing = false
                    }
                } label: {
                    HStack {
                        Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        if isSyncing || store.isSyncing { ProgressView() }
                    }
                }
                .disabled(isSyncing || store.isSyncing)

                #if DEBUG
                if DemoMode.isOn {
                    Toggle("Simulate offline (demo)", isOn: $simulateOffline)
                        .onChange(of: simulateOffline) {
                            DemoMode.server?.isOffline = simulateOffline
                            Task { await viewModel.load() }
                        }
                        .accessibilityIdentifier("simulateOfflineToggle")
                }
                #endif
            } header: {
                Text("Sync")
            } footer: {
                Text("Offline, Kira saves your changes on this phone and sends them to your sheet once you're connected again.")
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 10) {
            ProfileAvatar(name: name, size: 80)
            Text(name.trimmingCharacters(in: .whitespaces).isEmpty ? "Hi there" : name)
                .font(.title2.weight(.bold))
                .accessibilityIdentifier("profileName")
            if let since = viewModel.stats.trackingSince {
                Text("Tracking since \(since.formatted(.dateTime.month(.wide).year()))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    // MARK: - Stats

    private var statsGrid: some View {
        let stats = viewModel.stats
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            statTile(
                icon: "leaf.fill", color: .savings,
                value: Money.rupiah(stats.savedAllTime),
                label: "Saved instead, all time",
                id: "statSavedAllTime"
            )
            statTile(
                icon: "flame.fill", color: .orange,
                value: stats.streakDays == 1 ? "1 day" : "\(stats.streakDays) days",
                label: "Logging streak",
                id: "statStreak"
            )
            statTile(
                icon: "checkmark.seal.fill", color: .needs,
                value: stats.monthsBudgeted == 0 ? "–" : "\(stats.monthsUnderBudget) of \(stats.monthsBudgeted)",
                label: "Past months within budget",
                id: "statUnderBudget"
            )
            statTile(
                icon: "list.bullet.rectangle.fill", color: .wants,
                value: "\(stats.entriesLogged)",
                label: "Entries logged",
                id: "statEntries"
            )
        }
    }

    private func statTile(icon: String, color: Color, value: String, label: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
            Text(value)
                .font(.title3.weight(.bold))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

#Preview {
    DemoPreview { ProfileView() }
}
