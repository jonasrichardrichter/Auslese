import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmingForget = false

    var body: some View {
        @Bindable var model = model
        let learned = Signal.allCases.filter { model.preferences.emphasis($0) != .usual }
        let bias = model.preferences.groupingBias

        Form {
            Section {
                Toggle(isOn: $model.downloadForAnalysis) {
                    Label("Download previews from iCloud for analysis", systemImage: "icloud.and.arrow.down")
                }
            } footer: {
                Text("Photos fetches small previews of photos that are only in iCloud. They're analyzed on this Mac like everything else.")
            }

            Section {
                if model.preferences.learnedGroups == 0 {
                    Text("Auslese learns from the groups you finish. Nothing yet.")
                        .foregroundStyle(.secondary)
                } else {
                    if learned.isEmpty {
                        Text("Your choices match the defaults so far.").foregroundStyle(.secondary)
                    }
                    ForEach(learned) { signal in
                        let emphasis = model.preferences.emphasis(signal)
                        LabeledContent {
                            Label(emphasis.rawValue, systemImage: emphasis == .more ? "arrow.up" : "arrow.down")
                                .foregroundStyle(emphasis == .more ? Color.green : Color.orange)
                        } label: {
                            Label(signal.title, systemImage: signal.symbol)
                        }
                    }
                    if abs(bias) > 0.02 {
                        LabeledContent {
                            Text(bias > 0 ? "Groups a little more" : "Groups a little less")
                        } label: {
                            Label("Grouping", systemImage: "square.stack.3d.up")
                        }
                    }
                    Text("Based on \(model.preferences.learnedGroups.formatted()) finished groups.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Reset Learning", systemImage: "arrow.counterclockwise", action: model.resetLearning)
                    .disabled(model.preferences.learnedGroups == 0)
            } header: {
                Label("What Auslese Has Learned", systemImage: "sparkles")
            }

            Section {
                Button("Forget Review History…", systemImage: "clock.arrow.circlepath") { confirmingForget = true }
            } footer: {
                Text("Photos you've already reviewed will be suggested again. Nothing in Photos changes.")
            }
        }
        .formStyle(.grouped)
        .tint(Color.brand)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .confirmationDialog("Forget your review history?", isPresented: $confirmingForget) {
            Button("Forget", role: .destructive, action: model.forgetHistory)
        } message: {
            Text("Staged choices that haven't been applied yet are discarded too.")
        }
    }
}
