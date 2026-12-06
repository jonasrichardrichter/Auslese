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
    @State private var model = MockSource.launchCount > 0 ? AppModel(source: MockSource(count: MockSource.launchCount)) : AppModel()

    var body: some Scene {
        Window(.appName, id: "main") {
            ContentView()
                .environment(model)
                .task {
                    // Unit tests run inside the app; keep them away from the real library and database.
                    guard !AppModel.isTesting else { return }
                    #if DEBUG
                        model.isTestRun = AppModel.defaults.bool(forKey: DeveloperCommands.testRunKey)
                    #endif
                    await model.start()
                }
        }
        .defaultSize(
            WindowSize.screenshots
                ? WindowSize.screenshot
                : model.settings.hasCompletedOnboarding ? WindowSize.app : WindowSize.onboarding
        )
        .restorationBehavior(WindowSize.screenshots ? .disabled : .automatic)
        .commands {
            ReviewCommands(model: model)
            #if DEBUG
                DeveloperCommands(model: model)
            #endif
        }

        Window(.menuAbout, id: "about") {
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

        #if DEBUG
            Window(Text(verbatim: "Developer"), id: DeveloperCommands.window) {
                DeveloperView()
                    .environment(model)
            }
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
        #endif
    }
}

/// Onboarding sits in a compact window; the app grows to a roomy one once it starts.
enum WindowSize {
    static let onboarding = CGSize(width: 860, height: 600)
    static let app = CGSize(width: 1240, height: 820)

    /// `-AusleseScreenshots YES` (scripts/screenshots.sh): a fresh window that fits a 1440×900 App Store
    /// screenshot with a margin around it.
    static let screenshots = UserDefaults.standard.bool(forKey: "AusleseScreenshots")
    static let screenshot = CGSize(width: 1240, height: 740)
}
