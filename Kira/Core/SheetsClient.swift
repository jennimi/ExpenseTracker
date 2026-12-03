//
//  SheetsClient.swift
//  Kira
//
//  Talks to the Google Sheets API v4 directly. One tab = one table.
//  Rows are matched by their `id` column. Columns are defined in SheetsSchema.
//  With an OfflineStore attached, reads fall back to the last copy and changes made
//  offline are queued and sent later (see OfflineStore).
//

import Foundation

enum SheetsError: LocalizedError {
    case notConfigured
    case auth(String)
    case invalidResponse
    case invalid(String)
    case server(String)
    /// Google is busy or down (429 / 5xx). Worth retrying later.
    case unavailable(String)
    case notFound
    /// No connection and nothing saved on the phone yet.
    case offline

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Sheets is not configured. Set spreadsheetID in Core/SheetsConfig.swift and add service-account.json."
        case .auth(let message):
            return message
        case .invalidResponse:
            return "Unexpected response from Google."
        case .invalid(let message):
            return message
        case .server(let message), .unavailable(let message):
            return message
        case .notFound:
            return "Record not found."
        case .offline:
            return "You're offline, and Kira hasn't loaded this data on this phone yet. Connect to the internet once and it'll work offline after that."
        }
    }
}

struct SheetsClient {
    /// The client the app uses. Demo mode and previews swap in one backed by FakeSheetsServer.
    static var shared: SheetsClient = {
        var client = SheetsClient()
        if client.isConfigured { client.store = .onDisk(for: client.spreadsheetID) }
        return client
    }()

    static var baseURL = "https://sheets.googleapis.com/v4/spreadsheets/"

    var spreadsheetID: String = SheetsConfig.spreadsheetID
    var isConfigured: Bool = SheetsConfig.isConfigured
    var session: URLSession = .shared
    var accessToken: () async throws -> String = { try await ServiceAccountAuth.shared.accessToken() }
    /// Cache and outbox for working offline; nil talks to Sheets directly.
    var store: OfflineStore?

    // MARK: - CRUD

    func list<Row: Decodable>(_ tab: String) async throws -> [Row] {
        let headers = try SheetsSchema.headers(for: tab)
        let rows = try await rows(of: tab)
        let objects: [[String: Any]] = rows.compactMap { row in
            var object: [String: Any] = [:]
            // An empty cell means "no value", so optional fields decode as nil rather than "".
            // (Sheets also leaves trailing empty cells out of the row entirely.)
            for (index, header) in headers.enumerated() where index < row.count {
                if let text = row[index] as? String, text.isEmpty { continue }
                object[header] = row[index]
            }
            let id = object["id"] as? String ?? ""
            return id.isEmpty ? nil : object
        }

        let data = try JSONSerialization.data(withJSONObject: objects)
        return try SheetsCoding.makeDecoder().decode([Row].self, from: data)
    }

    func insert<Row: Encodable>(_ tab: String, _ row: Row) async throws {
        let cells = try Self.cells(for: row, headers: SheetsSchema.headers(for: tab))
        guard let id = (cells.first as? String).flatMap(UUID.init(uuidString:)) else { throw SheetsError.invalidResponse }
        try await perform(PendingChange(kind: .insert, tab: tab, rowID: id, cells: cells.map(SheetCell.init)))
    }

    func update<Row: Encodable>(_ tab: String, id: UUID, _ row: Row) async throws {
        let cells = try Self.cells(for: row, headers: SheetsSchema.headers(for: tab))
        try await perform(PendingChange(kind: .update, tab: tab, rowID: id, cells: cells.map(SheetCell.init)))
    }

    func delete(_ tab: String, id: UUID) async throws {
        try await perform(PendingChange(kind: .delete, tab: tab, rowID: id, cells: nil))
    }

    /// Sends anything queued while offline. Safe to call any time.
    func syncPending() async {
        await store?.sync(using: self)
    }

    // MARK: - Offline fallback

    /// A tab's data rows: from Sheets when reachable, otherwise the copy on the phone.
    private func rows(of tab: String) async throws -> [[Any]] {
        guard let store else { return try await remoteRows(of: tab) }
        await store.sync(using: self)
        do {
            let rows = try await remoteRows(of: tab)
            store.markOnline()
            return store.storeFetched(rows, tab: tab)
        } catch where error.isOffline {
            store.markOffline()
            guard let cached = store.cachedRows(tab) else { throw SheetsError.offline }
            return cached
        }
    }

    /// Sends the change, or queues it when there's no connection (or older changes are still
    /// waiting, so they keep their order). Errors other than being offline are thrown as usual.
    private func perform(_ change: PendingChange) async throws {
        guard let store else { return try await send(change) }
        await store.sync(using: self)
        if store.pendingCount > 0 {
            store.enqueue(change)
            return
        }
        do {
            try await send(change)
            store.markOnline()
            store.applySent(change)
        } catch where error.isOffline {
            store.markOffline()
            store.enqueue(change)
        }
    }

    // MARK: - Talking to Sheets

    /// Applies one change to the spreadsheet itself.
    func send(_ change: PendingChange) async throws {
        let headers = try SheetsSchema.headers(for: change.tab)
        let tab = change.tab
        let cells = change.cells?.map(\.value) ?? []
        switch change.kind {
        case .insert:
            _ = try await request(
                "POST",
                "/values/\(tab)!A:A:append",
                query: Self.rawInput + [URLQueryItem(name: "insertDataOption", value: "INSERT_ROWS")],
                body: ["values": [cells]]
            )
        case .update:
            let rowNumber = try await rowNumber(in: tab, id: change.rowID)
            let last = Self.lastColumn(of: headers)
            _ = try await request(
                "PUT",
                "/values/\(tab)!A\(rowNumber):\(last)\(rowNumber)",
                query: Self.rawInput,
                body: ["values": [cells]]
            )
        case .delete:
            try await remoteDelete(tab, id: change.rowID)
        }
    }

    private func remoteRows(of tab: String) async throws -> [[Any]] {
        let headers = try SheetsSchema.headers(for: tab)
        let json = try await request(
            "GET",
            "/values/\(tab)!A2:\(Self.lastColumn(of: headers))",
            query: [URLQueryItem(name: "valueRenderOption", value: "UNFORMATTED_VALUE")]
        )
        return json["values"] as? [[Any]] ?? []
    }

    private func remoteDelete(_ tab: String, id: UUID) async throws {
        let rowNumber = try await rowNumber(in: tab, id: id)
        let sheetID = try await sheetID(of: tab)
        let deleteRows: [String: Any] = [
            "deleteDimension": [
                "range": [
                    "sheetId": sheetID,
                    "dimension": "ROWS",
                    "startIndex": rowNumber - 1,
                    "endIndex": rowNumber
                ]
            ]
        ]
        _ = try await request("POST", ":batchUpdate", body: ["requests": [deleteRows]])
    }

    // MARK: - Lookups

    /// 1-based sheet row for the record with this id (row 1 is the header).
    private func rowNumber(in tab: String, id: UUID) async throws -> Int {
        let json = try await request("GET", "/values/\(tab)!A:A")
        let column = json["values"] as? [[Any]] ?? []
        let wanted = id.uuidString.lowercased()

        guard let index = column.firstIndex(where: { ($0.first as? String)?.lowercased() == wanted }) else {
            throw SheetsError.notFound
        }
        return index + 1
    }

    private func sheetID(of tab: String) async throws -> Int {
        let json = try await request(
            "GET", "",
            query: [URLQueryItem(name: "fields", value: "sheets.properties(sheetId,title)")]
        )
        let sheets = json["sheets"] as? [[String: Any]] ?? []
        let match = sheets.compactMap { $0["properties"] as? [String: Any] }
            .first { $0["title"] as? String == tab }

        guard let id = match?["sheetId"] as? Int else { throw SheetsError.notFound }
        return id
    }

    // MARK: - Transport

    static let rawInput = [URLQueryItem(name: "valueInputOption", value: "RAW")]

    /// `path` is appended to `.../spreadsheets/<id>`, e.g. "/values/expense!A2:H" or ":batchUpdate".
    func request(
        _ method: String,
        _ path: String,
        query: [URLQueryItem] = [],
        body: [String: Any]? = nil,
        isRetry: Bool = false
    ) async throws -> [String: Any] {
        guard isConfigured else { throw SheetsError.notConfigured }

        var components = URLComponents(string: Self.baseURL + spreadsheetID + path)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw SheetsError.invalidResponse }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = method
        urlRequest.timeoutInterval = 30
        urlRequest.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        if let body {
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
            urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (data, response) = try await session.data(for: urlRequest)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0

        if status == 401 && !isRetry {
            ServiceAccountAuth.shared.invalidateAccessToken()
            return try await request(method, path, query: query, body: body, isRetry: true)
        }

        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (200..<300).contains(status) else {
            let message = Self.message(forStatus: status, json: json)
            if status == 429 || status >= 500 { throw SheetsError.unavailable(message) }
            throw SheetsError.server(message)
        }
        return json
    }

    private static func message(forStatus status: Int, json: [String: Any]) -> String {
        let google = (json["error"] as? [String: Any])?["message"] as? String
        let email = ServiceAccountCredentials.load()?.client_email ?? "the service account"

        switch status {
        case 403:
            return "No access to the spreadsheet. Share it with \(email) as Editor, and make sure the Google Sheets API is enabled."
        case 404:
            return "Spreadsheet not found. Check spreadsheetID in SheetsConfig.swift."
        default:
            return google ?? "Google Sheets request failed (\(status))"
        }
    }

    // MARK: - Row mapping

    /// Model -> ordered cell values matching the tab's column order.
    private static func cells<Row: Encodable>(for row: Row, headers: [String]) throws -> [Any] {
        let data = try SheetsCoding.makeEncoder().encode(row)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SheetsError.invalidResponse
        }
        return headers.map { object[$0] ?? "" }
    }

    static func lastColumn(of headers: [String]) -> String {
        String(UnicodeScalar(UInt8(64 + headers.count)))   // 8 columns -> "H"
    }
}
