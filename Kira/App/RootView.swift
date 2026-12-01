//
//  RootView.swift
//  Kira
//
//  Shows setup help if config is missing, prepares the sheet on first run, then the app.
//

import SwiftUI

struct RootView: View {
    @State private var isReady = false
    @State private var errorMessage: String?
    @State private var attempt = 0

    var body: some View {
        if !SheetsClient.shared.isConfigured {
            ContentUnavailableView(
                "Sheets not configured",
                systemImage: "gearshape",
                description: Text("Set spreadsheetID in Core/SheetsConfig.swift and add service-account.json to the Kira folder.")
            )
        } else if isReady {
            MainTabView()
        } else {
            VStack(spacing: 16) {
                if let errorMessage {
                    Text(errorMessage)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.red)
                    Button("Retry") {
                        self.errorMessage = nil
                        attempt += 1
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    ProgressView("Preparing your sheet…")
                }
            }
            .padding(32)
            .task(id: attempt) { await prepareSheet() }
        }
    }

    private func prepareSheet() async {
        do {
            #if DEBUG
            if DemoMode.isOn {
                try await DemoMode.seedSampleData()
                isReady = true
                return
            }
            #endif
            try await SheetsClient.shared.bootstrap()
            isReady = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct MainTabView: View {
    var body: some View {
        TabView {
            Tab("Plan", systemImage: "list.bullet.clipboard") {
                PlanView()
            }
            Tab("Chat", systemImage: "bubble.left.and.bubble.right") {
                ChatView()
            }
            Tab("Insights", systemImage: "chart.pie") {
                InsightsView()
            }
        }
        .tint(.accentPurple)
    }
}
