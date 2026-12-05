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
        .defaultWindowPlacement { _, context in
            let onboarding = !UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
            let size = onboarding ? WindowSize.onboarding : WindowSize.app
            let display = context.defaultDisplay.visibleRect.size
            return WindowPlacement(.center, size: CGSize(width: min(size.width, display.width), height: min(size.height, display.height)))
        }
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
