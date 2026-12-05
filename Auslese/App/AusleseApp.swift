import SwiftUI

@main
struct AusleseApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Auslese", id: "main") {
            ContentView()
                .environment(model)
                .task { await model.start() }
        }
        .defaultSize(UserDefaults.standard.bool(forKey: "hasCompletedOnboarding") ? WindowSize.app : WindowSize.onboarding)
        .commands { ReviewCommands(model: model) }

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
