//
//  OfflineStore.swift
//  Kira
//
//  Lets Kira work without a connection. SheetsClient keeps two things here:
//
//  - A cache: the last rows read from each tab, with not-yet-synced changes applied,
//    so screens can still show data offline.
//  - An outbox: creates, edits and deletes that couldn't reach Google. They're sent in
//    the order they were made once the connection is back (see `sync(using:)`).
//
//  Saved as one small JSON file so nothing is lost if the app is closed while offline.
//

import Foundation

/// A sheet cell as JSON can hold it: Sheets returns text and numbers only.
enum SheetCell: Codable, Equatable {
    case text(String)
    case number(Double)

    init(_ value: Any) {
        if let number = value as? NSNumber, !(value is String) {
            self = .number(number.doubleValue)
        } else {
            self = .text(value as? String ?? "\(value)")
        }
    }

    /// Whole numbers come back as Int so amounts decode exactly as they do from Sheets.
    var value: Any {
        switch self {
        case .text(let text): return text
        case .number(let number):
            if number == number.rounded(), abs(number) < 9_007_199_254_740_992 { return Int(number) }
            return number
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else {
            self = .text(try container.decode(String.self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .text(let text): try container.encode(text)
        case .number(let number): try container.encode(number)
        }
    }
}

/// One create, edit or delete waiting to be sent.
struct PendingChange: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case insert, update, delete }

    var id = UUID()
    let kind: Kind
    let tab: String
    /// The `id` of the row it changes.
    let rowID: UUID
    /// The full row for insert and update; nil for delete.
    let cells: [SheetCell]?
    var madeAt = Date()
}

@Observable
final class OfflineStore {
    private struct Snapshot: Codable {
        var tabs: [String: [[SheetCell]]] = [:]
        var outbox: [PendingChange] = []
        var bootstrapped = false
        var lastSyncedAt: Date?
    }

    /// Changes not yet in the spreadsheet, oldest first.
    private(set) var outbox: [PendingChange] = []
    /// The last request couldn't reach Google.
    private(set) var isOffline = false
    private(set) var isSyncing = false
    private(set) var lastSyncedAt: Date?
    /// Why the last sync stopped early, when it wasn't just being offline.
    private(set) var lastError: String?
    /// Goes up after queued changes reach the sheet or the connection comes back,
    /// so screens know to reload.
    private(set) var syncGeneration = 0

    var pendingCount: Int { outbox.count }

    /// Rows created or edited offline that haven't synced yet (for the little clock icon).
    var pendingRowIDs: Set<UUID> {
        Set(outbox.filter { $0.kind != .delete }.map(\.rowID))
    }

    @ObservationIgnored private var tabs: [String: [[SheetCell]]] = [:]
    @ObservationIgnored private var bootstrapped = false
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    @ObservationIgnored private let fileURL: URL?

    /// `fileURL` nil keeps everything in memory (demo mode and tests).
    init(fileURL: URL?) {
        self.fileURL = fileURL
        guard let fileURL,
              let data = try? Data(contentsOf: fileURL),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        tabs = snapshot.tabs
        outbox = snapshot.outbox
        bootstrapped = snapshot.bootstrapped
        lastSyncedAt = snapshot.lastSyncedAt
    }

    /// The store the real app uses for this spreadsheet, in Application Support.
    static func onDisk(for spreadsheetID: String) -> OfflineStore {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Kira", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return OfflineStore(fileURL: folder.appendingPathComponent("offline-\(spreadsheetID).json"))
    }

    // MARK: - Cache

    var isBootstrapped: Bool { bootstrapped }

    func markBootstrapped() {
        guard !bootstrapped else { return }
        bootstrapped = true
        save()
    }

    /// Rows as last seen (pending changes applied), or nil if this tab was never read online.
    func cachedRows(_ tab: String) -> [[Any]]? {
        tabs[tab]?.map { $0.map(\.value) }
    }

    /// Fresh rows from Sheets. Changes still waiting are laid on top, and the result is
    /// both cached and returned.
    func storeFetched(_ rows: [[Any]], tab: String) -> [[Any]] {
        var cells = rows.map { $0.map(SheetCell.init) }
        for change in outbox where change.tab == tab {
            Self.apply(change, to: &cells)
        }
        tabs[tab] = cells
        save()
        return cells.map { $0.map(\.value) }
    }

    /// A change that reached Sheets directly: keep the cache in step with it.
    func applySent(_ change: PendingChange) {
        guard var cells = tabs[change.tab] else { return }
        Self.apply(change, to: &cells)
        tabs[change.tab] = cells
        save()
    }

    // MARK: - Outbox

    /// Queues a change and shows it in the cache straight away.
    func enqueue(_ change: PendingChange) {
        outbox.append(change)
        if var cells = tabs[change.tab] {
            Self.apply(change, to: &cells)
            tabs[change.tab] = cells
        }
        save()
    }

    func markOnline() {
        if isOffline {
            isOffline = false
            syncGeneration += 1
        }
    }

    func markOffline() {
        isOffline = true
    }

    /// Sends queued changes in order. Stops at the first one that can't be sent because
    /// there's no connection, and keeps it and everything after it. Calls made while a sync
    /// is running wait for that one instead of sending twice.
    func sync(using client: SheetsClient) async {
        if let syncTask { return await syncTask.value }
        guard !outbox.isEmpty else { return }

        let task = Task { await self.sendQueued(using: client) }
        syncTask = task
        await task.value
        syncTask = nil
    }

    private func sendQueued(using client: SheetsClient) async {
        isSyncing = true
        defer { isSyncing = false }
        var sentAny = false

        while let change = outbox.first {
            do {
                try await client.send(change)
                outbox.removeFirst()
                sentAny = true
                lastError = nil
                markOnline()
            } catch where error.isOffline {
                markOffline()
                break
            } catch SheetsError.notFound {
                // Edited or deleted a row that's already gone from the sheet: nothing left to do.
                outbox.removeFirst()
            } catch SheetsError.server(let message), SheetsError.invalid(let message) {
                // The sheet refused it, and would again on every retry. Drop it and say so.
                outbox.removeFirst()
                lastError = "Couldn't sync a change: \(message)"
            } catch {
                // Sign-in or configuration trouble: keep the change and try again later.
                lastError = error.localizedDescription
                break
            }
            save()
        }

        if sentAny {
            lastSyncedAt = Date()
            syncGeneration += 1
            save()
        }
    }

    // MARK: - Helpers

    private static func apply(_ change: PendingChange, to rows: inout [[SheetCell]]) {
        let id = change.rowID.uuidString.lowercased()
        let matches: ([SheetCell]) -> Bool = { row in
            if case .text(let text) = row.first { return text.lowercased() == id }
            return false
        }
        switch change.kind {
        case .insert:
            if let cells = change.cells, !rows.contains(where: matches) { rows.append(cells) }
        case .update:
            if let cells = change.cells, let index = rows.firstIndex(where: matches) { rows[index] = cells }
        case .delete:
            rows.removeAll(where: matches)
        }
    }

    private func save() {
        guard let fileURL else { return }
        let snapshot = Snapshot(tabs: tabs, outbox: outbox, bootstrapped: bootstrapped, lastSyncedAt: lastSyncedAt)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

extension Error {
    /// The request never reached Google: no connection, lost it midway, or timed out.
    var isOffline: Bool {
        if case .offline? = self as? SheetsError { return true }
        guard let error = self as? URLError else { return false }
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost,
             .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff,
             .callIsActive, .secureConnectionFailed:
            return true
        default:
            return false
        }
    }
}
