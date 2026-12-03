//
//  SyncStatusBanner.swift
//  Kira
//
//  A small strip saying when Kira is offline, syncing, or has changes waiting.
//  Hidden when everything is in the sheet.
//

import SwiftUI

struct SyncStatusBanner: View {
    private var store: OfflineStore? { SheetsClient.shared.store }
    @State private var isRetrying = false

    var body: some View {
        if let store, let content = content(for: store) {
            HStack(alignment: .top, spacing: 10) {
                Group {
                    if store.isSyncing || isRetrying {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: content.icon)
                    }
                }
                .frame(width: 20)
                .foregroundStyle(content.tint)

                VStack(alignment: .leading, spacing: 2) {
                    Text(content.title)
                        .font(.subheadline.weight(.semibold))
                    if let detail = content.detail {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)

                if !store.isSyncing && store.pendingCount > 0 {
                    Button("Sync") {
                        isRetrying = true
                        Task {
                            await SyncMonitor.shared.syncNow()
                            isRetrying = false
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(.accentPurple)
                    .disabled(isRetrying)
                    .accessibilityIdentifier("syncNowButton")
                }
            }
            .padding(12)
            .background(content.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("syncStatusBanner")
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private struct Content {
        let icon: String
        let title: String
        let detail: String?
        let tint: Color
    }

    private func content(for store: OfflineStore) -> Content? {
        let waiting = store.pendingCount == 1 ? "1 change" : "\(store.pendingCount) changes"
        if store.isSyncing {
            return Content(icon: "arrow.triangle.2.circlepath", title: "Syncing \(waiting)…", detail: nil, tint: .accentPurple)
        }
        if store.isOffline {
            return Content(
                icon: "wifi.slash",
                title: "You're offline",
                detail: store.pendingCount > 0
                    ? "\(waiting) saved on this phone. They'll sync when you're back online."
                    : "Showing what was last loaded. You can still add expenses.",
                tint: .orange
            )
        }
        if let error = store.lastError {
            return Content(icon: "exclamationmark.triangle.fill", title: "Sync problem", detail: error, tint: .red)
        }
        if store.pendingCount > 0 {
            return Content(icon: "clock.arrow.circlepath", title: "\(waiting) waiting to sync", detail: nil, tint: .accentPurple)
        }
        return nil
    }
}

/// Marks a row that was created or edited offline and hasn't reached the sheet yet.
struct PendingSyncBadge: View {
    let id: UUID

    var body: some View {
        if SheetsClient.shared.store?.pendingRowIDs.contains(id) == true {
            Image(systemName: "clock.arrow.circlepath")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Not synced yet")
                .accessibilityIdentifier("pendingSyncBadge")
        }
    }
}
