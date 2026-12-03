//
//  UserProfile.swift
//  Kira
//
//  Small on-device preferences: the name Kira greets you by and light/dark mode.
//  Read with @AppStorage(UserProfile.nameKey) etc.
//

import SwiftUI

enum UserProfile {
    static let nameKey = "profileName"
    static let appearanceKey = "appearance"

    /// "Karyna Budi" -> "KB", "kira" -> "K", "" -> "".
    static func initials(of name: String) -> String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap(\.first)
            .map { String($0).uppercased() }
            .joined()
    }
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    /// nil follows the phone's setting.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// The circle in the Plan header: initials once a name is set, otherwise a person glyph.
struct ProfileAvatar: View {
    let name: String
    var size: CGFloat = 40

    var body: some View {
        let initials = UserProfile.initials(of: name)
        if initials.isEmpty {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: size))
                .foregroundStyle(.accentPurple)
        } else {
            Text(initials)
                .font(.system(size: size * 0.4, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(.accentPurple, in: Circle())
        }
    }
}
