//
//  KiraMemory.swift
//  Kira
//
//  The few things the user wants Kira to remember across chats ("I'm saving for a laptop",
//  "no impulse buys over Rp 200.000"). Plain text kept on the phone. Not the chat history:
//  each chat starts fresh, and the notes are small enough to fit the on-device model.
//

import Foundation

enum KiraMemory {
    static let key = "kiraMemoryNotes"
    /// Keeps the notes small; the on-device model has a short context.
    static let limit = 500

    static var notes: String {
        get { UserDefaults.standard.string(forKey: key) ?? "" }
        set { UserDefaults.standard.set(String(newValue.prefix(limit)), forKey: key) }
    }
}
