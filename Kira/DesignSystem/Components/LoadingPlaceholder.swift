//
//  LoadingPlaceholder.swift
//  Kira
//
//  While data loads, screens show their real layout as softly pulsing grey shapes
//  instead of zeros and empty states.
//

import SwiftUI

private struct LoadingPlaceholder: ViewModifier {
    let isActive: Bool
    @State private var dimmed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .redacted(reason: isActive ? .placeholder : [])
            .opacity(isActive && dimmed ? 0.45 : 1)
            .allowsHitTesting(!isActive)
            .accessibilityHidden(isActive)
            .onChange(of: isActive, initial: true) {
                guard isActive, !reduceMotion else { dimmed = false; return }
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { dimmed = true }
            }
    }
}

extension View {
    /// Shows this view as a pulsing placeholder while `isActive`.
    func loadingPlaceholder(_ isActive: Bool) -> some View {
        modifier(LoadingPlaceholder(isActive: isActive))
    }

    /// Runs `action` after changes made offline reach the sheet, or the connection comes back.
    func reloadOnSync(_ action: @escaping () async -> Void) -> some View {
        onChange(of: SheetsClient.shared.store?.syncGeneration ?? 0) {
            Task { await action() }
        }
    }
}

/// Placeholder content for an expense row while it loads.
struct PlaceholderExpenseCard: View {
    var body: some View {
        ExpenseCard(
            icon: "square.fill",
            title: "Loading expense",
            subCategory: "Subcategory",
            amount: 100_000,
            date: "1 Jan 2026",
            color: .secondary,
            colorLight: Color(.systemGray5)
        )
        .loadingPlaceholder(true)
    }
}
