//
//  KeyboardDone.swift
//  Kira
//
//  The number pad has no return key, so give it a Done button above the keyboard,
//  and let a drag on the form dismiss it too.
//

import SwiftUI
import UIKit

extension View {
    func keyboardDoneButton() -> some View {
        self
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(
                            #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil
                        )
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("keyboardDoneButton")
                }
            }
    }
}
