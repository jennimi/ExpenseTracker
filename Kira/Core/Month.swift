//
//  Month.swift
//  Kira
//
//  Month arithmetic in the device's calendar and time zone, matching how dates are stored.
//

import Foundation

enum Month {
    /// Midnight on the first day of the month that contains `date`.
    static func start(of date: Date) -> Date {
        let calendar = Calendar.current
        return calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    static func adding(_ months: Int, to date: Date) -> Date {
        Calendar.current.date(byAdding: .month, value: months, to: start(of: date)) ?? date
    }

    static func isSame(_ a: Date, _ b: Date) -> Bool {
        Calendar.current.isDate(a, equalTo: b, toGranularity: .month)
    }

    /// "December 2026"
    static func title(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year())
    }
}
