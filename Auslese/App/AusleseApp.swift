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
        .defaultSize(width: 1240, height: 820)
        .commands { ReviewCommands(model: model) }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}
