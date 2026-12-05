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
                Toggle("Download previews from iCloud for analysis", isOn: $model.downloadForAnalysis)
            } footer: {
                Text("Photos fetches small previews of photos that are only in iCloud. They're analyzed on this Mac like everything else.")
            }

            Section("What Auslese Has Learned") {
                if model.preferences.learnedGroups == 0 {
                    Text("Auslese learns from the groups you finish. Nothing yet.")
                        .foregroundStyle(.secondary)
                } else {
                    if learned.isEmpty {
                        Text("Your choices match the defaults so far.").foregroundStyle(.secondary)
                    }
                    ForEach(learned) { signal in
                        LabeledContent(signal.title, value: model.preferences.emphasis(signal).rawValue)
                    }
                    if abs(bias) > 0.02 {
                        LabeledContent("Grouping", value: bias > 0 ? "Groups a little more" : "Groups a little less")
                    }
                    Text("Based on \(model.preferences.learnedGroups.formatted()) finished groups.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Reset Learning", action: model.resetLearning)
                    .disabled(model.preferences.learnedGroups == 0)
            }

            Section {
                Button("Forget Review History…") { confirmingForget = true }
            } footer: {
                Text("Photos you've already reviewed will be suggested again. Nothing in Photos changes.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .confirmationDialog("Forget your review history?", isPresented: $confirmingForget) {
            Button("Forget", role: .destructive, action: model.forgetHistory)
        } message: {
            Text("Staged choices that haven't been applied yet are discarded too.")
        }
    }
}
