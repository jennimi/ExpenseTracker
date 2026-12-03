//
//  FakeSheetsServer.swift
//  Kira
//
//  An in-memory stand-in for the Google Sheets API, used by demo mode, previews and tests.
//  It answers only the requests SheetsClient makes, and returns cells the way Sheets does
//  with valueRenderOption=UNFORMATTED_VALUE: numbers as numbers, text as text,
//  trailing empty cells and rows left out. Debug builds only; it never touches the network.
//

#if DEBUG
import Foundation

nonisolated final class FakeSheetsServer: @unchecked Sendable {
    private struct Tab {
        let sheetID: Int
        let title: String
        var rows: [[Any]]
    }

    let spreadsheetID: String
    private let lock = NSLock()
    private var tabs: [Tab] = []
    private var nextSheetID = 100
    private var queuedFailures: [(status: Int, message: String)] = []
    private var requests: [String] = []
    private var offline = false

    init(spreadsheetID: String = "fake-\(UUID().uuidString)") {
        self.spreadsheetID = spreadsheetID
        FakeSheetsURLProtocol.register(self)
    }

    /// A client whose requests all go to this server. `store` adds offline support.
    @MainActor
    func makeClient(store: OfflineStore? = nil) -> SheetsClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeSheetsURLProtocol.self]
        return SheetsClient(
            spreadsheetID: spreadsheetID,
            isConfigured: true,
            session: URLSession(configuration: configuration),
            accessToken: { "fake-token" },
            store: store
        )
    }

    /// While true, every request fails the way it does with no internet connection.
    var isOffline: Bool {
        get { lock.withLock { offline } }
        set { lock.withLock { offline = newValue } }
    }

    // MARK: - Inspection and setup for tests

    var tabTitles: [String] {
        lock.withLock { tabs.map(\.title) }
    }

    /// All rows of a tab, header included, as stored.
    func rows(of title: String) -> [[Any]] {
        lock.withLock { tabs.first { $0.title == title }?.rows ?? [] }
    }

    /// Creates a tab with exactly these rows (for example an old header layout).
    func addTab(_ title: String, rows: [[Any]]) {
        lock.withLock {
            tabs.append(Tab(sheetID: nextSheetID, title: title, rows: rows))
            nextSheetID += 1
        }
    }

    /// The next request answers with this status instead of being handled.
    func failNextRequest(status: Int, message: String = "Simulated failure") {
        lock.withLock { queuedFailures.append((status, message)) }
    }

    /// "METHOD path" of every request received, oldest first.
    var requestLog: [String] {
        lock.withLock { requests }
    }

    // MARK: - Request handling

    func handle(method: String, url: URL, body: Data?) -> (status: Int, json: [String: Any]) {
        lock.lock()
        defer { lock.unlock() }

        let prefix = "/v4/spreadsheets/\(spreadsheetID)"
        let rest = String(url.path.dropFirst(prefix.count))
        requests.append("\(method) \(rest)")

        if !queuedFailures.isEmpty {
            let failure = queuedFailures.removeFirst()
            return (failure.status, ["error": ["code": failure.status, "message": failure.message]])
        }

        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let bodyJSON = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]

        do {
            switch (method, rest) {
            case ("GET", ""):
                return (200, metadata())
            case ("POST", ":batchUpdate"):
                return (200, try batchUpdate(bodyJSON))
            case ("GET", "/values:batchGet"):
                let ranges = query.filter { $0.name == "ranges" }.compactMap(\.value)
                return (200, ["valueRanges": try ranges.map(readRange)])
            case ("POST", _) where rest.hasPrefix("/values/") && rest.hasSuffix(":append"):
                let range = String(rest.dropFirst("/values/".count).dropLast(":append".count))
                return (200, try append(range: range, values: bodyJSON["values"] as? [[Any]] ?? []))
            case ("GET", _) where rest.hasPrefix("/values/"):
                return (200, try readRange(String(rest.dropFirst("/values/".count))))
            case ("PUT", _) where rest.hasPrefix("/values/"):
                let range = String(rest.dropFirst("/values/".count))
                return (200, try write(range: range, values: bodyJSON["values"] as? [[Any]] ?? []))
            default:
                return (404, ["error": ["code": 404, "message": "Fake server: unhandled \(method) \(rest)"]])
            }
        } catch {
            return (400, ["error": ["code": 400, "message": "\(error)"]])
        }
    }

    private func metadata() -> [String: Any] {
        ["sheets": tabs.map { ["properties": ["sheetId": $0.sheetID, "title": $0.title]] }]
    }

    private func batchUpdate(_ body: [String: Any]) throws -> [String: Any] {
        let requests = body["requests"] as? [[String: Any]] ?? []
        for request in requests {
            if let add = request["addSheet"] as? [String: Any],
               let title = (add["properties"] as? [String: Any])?["title"] as? String {
                guard !tabs.contains(where: { $0.title == title }) else {
                    throw FakeError("A sheet with the name \"\(title)\" already exists.")
                }
                tabs.append(Tab(sheetID: nextSheetID, title: title, rows: []))
                nextSheetID += 1
            } else if let delete = request["deleteDimension"] as? [String: Any],
                      let range = delete["range"] as? [String: Any],
                      let sheetID = range["sheetId"] as? Int,
                      let start = range["startIndex"] as? Int,
                      let end = range["endIndex"] as? Int,
                      let index = tabs.firstIndex(where: { $0.sheetID == sheetID }) {
                let rows = tabs[index].rows
                let upper = min(end, rows.count)
                if start < upper { tabs[index].rows.removeSubrange(start..<upper) }
            } else {
                throw FakeError("Unsupported batchUpdate request: \(request.keys.sorted())")
            }
        }
        return ["replies": requests.map { _ in [String: Any]() }]
    }

    private func readRange(_ a1: String) throws -> [String: Any] {
        let range = try A1Range(a1)
        let index = try tabIndex(range.tab)
        let rows = tabs[index].rows

        let firstRow = (range.startRow ?? 1) - 1
        let lastRow = min((range.endRow ?? rows.count) - 1, rows.count - 1)
        var values: [[Any]] = []
        if firstRow <= lastRow {
            for rowIndex in firstRow...lastRow {
                let row = rows[rowIndex]
                let upper = min(range.endColumn, row.count - 1)
                let slice = range.startColumn <= upper ? Array(row[range.startColumn...upper]) : []
                values.append(Self.trimmed(slice))
            }
        }
        while let last = values.last, last.isEmpty { values.removeLast() }

        var result: [String: Any] = ["range": a1, "majorDimension": "ROWS"]
        if !values.isEmpty { result["values"] = values }
        return result
    }

    private func write(range a1: String, values: [[Any]]) throws -> [String: Any] {
        let range = try A1Range(a1)
        let index = try tabIndex(range.tab)
        let startRow = (range.startRow ?? 1) - 1
        for (offset, row) in values.enumerated() {
            setRow(tab: index, row: startRow + offset, column: range.startColumn, values: row)
        }
        return ["updatedRange": a1, "updatedRows": values.count]
    }

    /// Like Sheets, appends after the last row that has any content.
    private func append(range a1: String, values: [[Any]]) throws -> [String: Any] {
        let range = try A1Range(a1)
        let index = try tabIndex(range.tab)
        let lastFilled = tabs[index].rows.lastIndex { !Self.trimmed($0).isEmpty } ?? -1
        for (offset, row) in values.enumerated() {
            setRow(tab: index, row: lastFilled + 1 + offset, column: 0, values: row)
        }
        return ["updates": ["updatedRows": values.count]]
    }

    private func setRow(tab: Int, row: Int, column: Int, values: [Any]) {
        while tabs[tab].rows.count <= row { tabs[tab].rows.append([]) }
        var cells = tabs[tab].rows[row]
        while cells.count < column + values.count { cells.append("") }
        for (offset, value) in values.enumerated() {
            cells[column + offset] = value is NSNull ? "" : value
        }
        tabs[tab].rows[row] = cells
    }

    private func tabIndex(_ title: String) throws -> Int {
        guard let index = tabs.firstIndex(where: { $0.title == title }) else {
            throw FakeError("Unable to parse range: \(title)")
        }
        return index
    }

    /// Sheets leaves out empty cells at the end of a row.
    private static func trimmed(_ row: [Any]) -> [Any] {
        var row = row
        while let last = row.last, (last as? String)?.isEmpty == true { row.removeLast() }
        return row
    }
}

nonisolated private struct FakeError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

/// Parses ranges such as "expense!A2:H", "expense!A:A", "expense!A5:H5" and "expense!1:1".
nonisolated private struct A1Range {
    let tab: String
    let startColumn: Int
    let endColumn: Int
    let startRow: Int?
    let endRow: Int?

    init(_ text: String) throws {
        let parts = text.split(separator: "!", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { throw FakeError("Unable to parse range: \(text)") }
        tab = parts[0]

        let ends = parts[1].split(separator: ":").map(String.init)
        guard ends.count == 2 else { throw FakeError("Unable to parse range: \(text)") }
        let start = Self.cell(ends[0])
        let end = Self.cell(ends[1])

        startColumn = start.column ?? 0
        endColumn = end.column ?? Int.max - 1
        startRow = start.row
        endRow = end.row
    }

    /// "B12" -> (column 1, row 12). Either part may be missing.
    private static func cell(_ text: String) -> (column: Int?, row: Int?) {
        let letters = text.prefix { $0.isLetter }
        let digits = text.dropFirst(letters.count)
        let column = letters.isEmpty ? nil : letters.uppercased().unicodeScalars
            .reduce(0) { $0 * 26 + Int($1.value) - 64 } - 1
        return (column, Int(digits))
    }
}

// MARK: - URLProtocol

nonisolated final class FakeSheetsURLProtocol: URLProtocol {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var servers: [String: FakeSheetsServer] = [:]

    static func register(_ server: FakeSheetsServer) {
        lock.withLock { servers[server.spreadsheetID] = server }
    }

    private static func server(for url: URL) -> FakeSheetsServer? {
        lock.withLock {
            servers.first { url.path.hasPrefix("/v4/spreadsheets/\($0.key)") }?.value
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }

        if let server = Self.server(for: url), server.isOffline {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }

        let status: Int
        let json: [String: Any]
        if let server = Self.server(for: url) {
            (status, json) = server.handle(method: request.httpMethod ?? "GET", url: url, body: Self.body(of: request))
        } else {
            (status, json) = (404, ["error": ["code": 404, "message": "Requested entity was not found."]])
        }

        let data = (try? JSONSerialization.data(withJSONObject: json)) ?? Data()
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// URLSession moves the body into a stream before it reaches a URLProtocol.
    private static func body(of request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
#endif
