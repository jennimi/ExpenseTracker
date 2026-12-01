//
//  MonthSwitcher.swift
//  Kira
//
//  "‹ December 2026 ›". Future months are blocked: there is nothing to show yet.
//

import SwiftUI

struct MonthSwitcher: View {
    @Binding var month: Date

    private var isCurrentMonth: Bool { Month.isSame(month, Date()) }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                month = Month.adding(-1, to: month)
            } label: {
                Image(systemName: "chevron.left")
            }
            .accessibilityLabel("Previous month")

            Text(Month.title(month))
                .contentTransition(.numericText())
                .accessibilityIdentifier("monthTitle")

            Button {
                month = Month.adding(1, to: month)
            } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(isCurrentMonth)
            .opacity(isCurrentMonth ? 0.3 : 1)
            .accessibilityLabel("Next month")
        }
        .font(.subheadline)
        .buttonStyle(.plain)
        .animation(.default, value: month)
    }
}

#Preview {
    MonthSwitcher(month: .constant(Date()))
}
