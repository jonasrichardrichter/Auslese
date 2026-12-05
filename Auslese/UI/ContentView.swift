import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            switch model.screen {
            case .onboarding: OnboardingView()
            case .access: AccessView()
            case .setup: ScanView()
            case .review: ReviewView()
            }
        }
        .frame(minWidth: 920, minHeight: 620)
        .tint(Color.brand)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshAccess()
        }
        .alert("Something Went Wrong", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

struct AccessView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ContentUnavailableView {
            Label("Access to Photos", systemImage: "photo.on.rectangle.angled")
        } description: {
            Text("Auslese looks for similar shots in your Photos library, including iCloud Photos. Everything is analyzed on this Mac.")
        } actions: {
            if model.canAskForAccess {
                Button("Continue", systemImage: "photo.badge.checkmark") { Task { await model.requestAccess() } }
                    .buttonStyle(VividButtonStyle())
            } else {
                Button("Open Privacy Settings", systemImage: "gearshape") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!)
                }
                .buttonStyle(VividButtonStyle())
            }
        }
        .vividBackground()
    }
}
