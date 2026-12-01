//
//  SheetsCoding.swift
//  Kira
//
//  Dates are stored as plain text in the sheet:
//  `created_at` as an ISO 8601 timestamp, everything else as `yyyy-MM-dd` in the device's time zone.
//

import Foundation

enum SheetsCoding {
    private static let timestampKey = "created_at"

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            if encoder.codingPath.last?.stringValue == timestampKey {
                try container.encode(timestampString(from: date))
            } else {
                try container.encode(dateOnlyString(from: date))
            }
        }
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)

            if let date = parseDateOnly(text) ?? parseTimestamp(text) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unrecognised date format: \(text)"
            )
        }
        return decoder
    }

    /// The formatter truncates to milliseconds, and a parsed timestamp is often a hair below
    /// its exact millisecond, so saving it again would lose 1 ms each time. Round to the nearest
    /// millisecond and format from the middle of it, so a read-then-save keeps the same text.
    private static func timestampString(from date: Date) -> String {
        let milliseconds = (date.timeIntervalSince1970 * 1000).rounded()
        return Date(timeIntervalSince1970: (milliseconds + 0.5) / 1000)
            .formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    private static func dateOnlyString(from date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func parseDateOnly(_ text: String) -> Date? {
        let pieces = text.split(separator: "-")
        guard pieces.count == 3,
              pieces[0].count == 4,
              let year = Int(pieces[0]),
              let month = Int(pieces[1]),
              let day = Int(pieces[2]) else { return nil }
        return Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
    }

    private static func parseTimestamp(_ text: String) -> Date? {
        if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            return date
        }
        return try? Date(text, strategy: Date.ISO8601FormatStyle())
    }
}
