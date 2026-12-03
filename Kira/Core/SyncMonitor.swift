//
//  SyncMonitor.swift
//  Kira
//
//  Decides when to send changes made offline: as soon as the phone gets a connection,
//  when the app comes back to the foreground, and every 30 seconds while some are waiting.
//

import Foundation
import Network

final class SyncMonitor {
    static let shared = SyncMonitor()

    private let pathMonitor = NWPathMonitor()
    private var retryTask: Task<Void, Never>?
    private var isStarted = false

    private init() {}

    func start() {
        guard !isStarted else { return }
        isStarted = true

        pathMonitor.pathUpdateHandler = { path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in await SyncMonitor.shared.syncNow() }
        }
        pathMonitor.start(queue: DispatchQueue(label: "Kira.SyncMonitor"))

        retryTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                if (SheetsClient.shared.store?.pendingCount ?? 0) > 0 {
                    await syncNow()
                }
            }
        }
    }

    /// Sends anything waiting. If nothing was waiting but Kira thought it was offline,
    /// a quick read checks whether the connection is back (and screens reload if so).
    func syncNow() async {
        let client = SheetsClient.shared
        guard let store = client.store else { return }
        if store.pendingCount > 0 {
            await client.syncPending()
        } else if store.isOffline {
            let _: [SubCategory]? = try? await client.list("sub_category")
        }
    }
}
