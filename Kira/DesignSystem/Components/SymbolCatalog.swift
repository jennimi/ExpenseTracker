//
//  SymbolCatalog.swift
//  Kira
//
//  Apple SF Symbols offered in the icon picker, grouped by theme.
//  Apple has no public API that lists every symbol, so the list lives here.
//  Names the device can't render are dropped at runtime, so nothing shows up blank.
//

import UIKit

struct SymbolGroup: Identifiable {
    let name: String
    let symbols: [String]
    var id: String { name }
}

enum SymbolCatalog {
    static let groups: [SymbolGroup] = rawGroups
        .map { SymbolGroup(name: $0.0, symbols: $0.1.filter(isAvailable)) }
        .filter { !$0.symbols.isEmpty }

    nonisolated static func isAvailable(_ name: String) -> Bool {
        UIImage(systemName: name) != nil
    }

    /// Matches the symbol name ("fork.knife" matches "fork" or "knife") or its group name.
    static func search(_ query: String) -> [SymbolGroup] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return groups }

        return groups.compactMap { group in
            let groupMatches = words.allSatisfy { group.name.lowercased().contains($0) }
            let matches = groupMatches ? group.symbols : group.symbols.filter { symbol in
                let readable = symbol.replacingOccurrences(of: ".", with: " ")
                return words.allSatisfy { readable.contains($0) }
            }
            return matches.isEmpty ? nil : SymbolGroup(name: group.name, symbols: matches)
        }
    }

    private static let rawGroups: [(String, [String])] = [
        ("Food & Drink", [
            "fork.knife", "cup.and.saucer.fill", "mug.fill", "takeoutbag.and.cup.and.straw.fill",
            "wineglass.fill", "birthday.cake.fill", "carrot.fill", "fish.fill", "frying.pan.fill",
            "popcorn.fill", "waterbottle.fill", "leaf.fill"
        ]),
        ("Shopping", [
            "cart.fill", "bag.fill", "basket.fill", "handbag.fill", "tshirt.fill", "shoe.fill",
            "gift.fill", "giftcard.fill", "tag.fill", "eyeglasses", "crown.fill", "sparkles"
        ]),
        ("Transport", [
            "car.fill", "car.side.fill", "bus.fill", "tram.fill", "train.side.front.car", "bicycle",
            "scooter", "airplane", "sailboat.fill", "fuelpump.fill", "parkingsign.circle.fill", "figure.walk"
        ]),
        ("Home & Bills", [
            "house.fill", "building.2.fill", "bolt.fill", "drop.fill", "flame.fill", "wifi",
            "phone.fill", "lightbulb.fill", "sofa.fill", "bed.double.fill", "washer.fill", "key.fill",
            "wrench.and.screwdriver.fill", "hammer.fill", "trash.fill"
        ]),
        ("Health & Care", [
            "heart.fill", "cross.case.fill", "cross.fill", "pills.fill", "stethoscope", "bandage.fill",
            "bubbles.and.sparkles.fill", "hands.sparkles.fill", "comb.fill", "scissors",
            "figure.run", "dumbbell.fill", "brain.head.profile"
        ]),
        ("Entertainment", [
            "ticket.fill", "film.fill", "tv.fill", "gamecontroller.fill", "music.note", "headphones",
            "guitars.fill", "book.fill", "theatermasks.fill", "paintpalette.fill", "camera.fill",
            "sportscourt.fill", "figure.pool.swim", "party.popper.fill"
        ]),
        ("Subscriptions & Tech", [
            "icloud.fill", "cloud.fill", "play.rectangle.fill", "app.badge.fill", "iphone",
            "laptopcomputer", "desktopcomputer", "applewatch", "server.rack",
            "antenna.radiowaves.left.and.right"
        ]),
        ("Money", [
            "creditcard.fill", "banknote.fill", "dollarsign.circle.fill", "wallet.bifold.fill",
            "building.columns.fill", "briefcase.fill", "chart.pie.fill", "chart.bar.fill",
            "percent", "arrow.left.arrow.right", "doc.text.fill", "receipt.fill"
        ]),
        ("People & Pets", [
            "person.fill", "person.2.fill", "figure.2.and.child.holdinghands", "stroller.fill",
            "teddybear.fill", "graduationcap.fill", "backpack.fill", "pencil",
            "pawprint.fill", "dog.fill", "cat.fill"
        ]),
        ("Travel", [
            "suitcase.fill", "map.fill", "globe.asia.australia.fill", "mappin.and.ellipse",
            "tent.fill", "beach.umbrella.fill", "mountain.2.fill"
        ]),
        ("Other", [
            "star.fill", "flag.fill", "bell.fill", "calendar", "clock.fill",
            "square.grid.2x2.fill", "questionmark.circle.fill", "ellipsis.circle.fill"
        ])
    ]
}
