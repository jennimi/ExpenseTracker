//
//  SymbolIcon.swift
//  Kira
//
//  An SF Symbol drawn inside a fixed square, so wide and narrow symbols
//  take up exactly the same space and grids stay even.
//

import SwiftUI

struct SymbolIcon: View {
    let name: String
    /// Size of the surrounding square.
    var boxSize: CGFloat = 52
    /// The symbol is scaled to fit inside this square, keeping its proportions.
    var glyphSize: CGFloat = 26

    var body: some View {
        Image(systemName: name)
            .resizable()
            .scaledToFit()
            .frame(width: glyphSize, height: glyphSize)
            .frame(width: boxSize, height: boxSize)
    }
}
