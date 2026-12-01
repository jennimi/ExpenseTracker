//
//  SubCategory.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 20/10/26.
//

import Foundation

enum CategoryKind: String, Codable, CaseIterable {
    case need
    case want

    var displayName: String {
        switch self {
        case .need: return "Needs"
        case .want: return "Wants"
        }
    }
}

struct SubCategory: Codable, Identifiable, Equatable {
    let id: UUID
    let kind: CategoryKind
    let name: String
    let icon: String
}
