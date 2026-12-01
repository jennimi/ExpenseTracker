//
//  KiraApp.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 15/10/26.
//

import SwiftUI

@main
struct KiraApp: App {
    /// Unit tests run inside the app; skip the UI so it doesn't touch the real sheet meanwhile.
    private let isRunningUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(DemoMode.launchArgument) {
            DemoMode.start()
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            if isRunningUnitTests {
                Color.clear
            } else {
                RootView()
            }
        }
    }
}
