//
//  Money.swift
//  Kira
//
//  Rupiah formatting. Amounts are whole rupiah, so no decimals: 2900000 -> "Rp 2.900.000".
//

import Foundation

enum Money {
    private static let locale = Locale(identifier: "id_ID")

    static func rupiah(_ amount: Int) -> String {
        let digits = abs(amount).formatted(.number.locale(locale).grouping(.automatic))
        return amount < 0 ? "-Rp \(digits)" : "Rp \(digits)"
    }

    static func rupiah(_ amount: Double) -> String {
        rupiah(Int(amount.rounded()))
    }
}
