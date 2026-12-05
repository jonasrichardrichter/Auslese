//
//  AusleseApp.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

@main
struct AusleseApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Auslese", id: "main") {
            ContentView()
                .environment(model)
                .task {
                    // Unit tests run inside the app; keep them away from the real library and database.
                    guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
                    await model.start()
                }
        }
        .defaultSize(UserDefaults.standard.bool(forKey: "hasCompletedOnboarding") ? WindowSize.app : WindowSize.onboarding)
        .commands { ReviewCommands(model: model) }

        Window("About Auslese", id: "about") {
            AboutView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .defaultLaunchBehavior(.suppressed)

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

/// Onboarding sits in a compact window; the app grows to a roomy one once it starts.
enum WindowSize {
    static let onboarding = CGSize(width: 860, height: 600)
    static let app = CGSize(width: 1240, height: 820)
}
