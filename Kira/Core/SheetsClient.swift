//
//  SheetsClient.swift
//  Kira
//
//  Talks to the Google Sheets API v4 directly. One tab = one table.
//  Rows are matched by their `id` column. Columns are defined in SheetsSchema.
//

import Foundation

enum SheetsError: LocalizedError {
    case notConfigured
    case auth(String)
    case invalidResponse
    case invalid(String)
    case server(String)
    case notFound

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
        case .server(let message):
            return message
        case .notFound:
            return "Record not found."
        }
    }
}

struct SheetsClient {
    /// The client the app uses. Demo mode and previews swap in one backed by FakeSheetsServer.
    static var shared = SheetsClient()

    static var baseURL = "https://sheets.googleapis.com/v4/spreadsheets/"

    var spreadsheetID: String = SheetsConfig.spreadsheetID
    var isConfigured: Bool = SheetsConfig.isConfigured
    var session: URLSession = .shared
    var accessToken: () async throws -> String = { try await ServiceAccountAuth.shared.accessToken() }

    // MARK: - CRUD

    func list<Row: Decodable>(_ tab: String) async throws -> [Row] {
        let headers = try SheetsSchema.headers(for: tab)
        let json = try await request(
            "GET",
            "/values/\(tab)!A2:\(Self.lastColumn(of: headers))",
            query: [URLQueryItem(name: "valueRenderOption", value: "UNFORMATTED_VALUE")]
        )

        let rows = json["values"] as? [[Any]] ?? []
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
        _ = try await request(
            "POST",
            "/values/\(tab)!A:A:append",
            query: Self.rawInput + [URLQueryItem(name: "insertDataOption", value: "INSERT_ROWS")],
            body: ["values": [cells]]
        )
    }

    func update<Row: Encodable>(_ tab: String, id: UUID, _ row: Row) async throws {
        let headers = try SheetsSchema.headers(for: tab)
        let rowNumber = try await rowNumber(in: tab, id: id)
        let last = Self.lastColumn(of: headers)
        _ = try await request(
            "PUT",
            "/values/\(tab)!A\(rowNumber):\(last)\(rowNumber)",
            query: Self.rawInput,
            body: ["values": [try Self.cells(for: row, headers: headers)]]
        )
    }

    func delete(_ tab: String, id: UUID) async throws {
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
            throw SheetsError.server(Self.message(forStatus: status, json: json))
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
