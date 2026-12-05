//
//  SettingsView.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

struct SettingsView: View {
    enum Pane: String { case scanning, learning }

    /// Shared with `ConfigureScanningButton`, which opens Settings on the Scanning pane.
    @AppStorage("settingsPane") private var pane = Pane.scanning

    var body: some View {
        TabView(selection: $pane) {
            Tab("Scanning", systemImage: "sparkle.magnifyingglass", value: Pane.scanning) { ScanningPane() }
            Tab("Learning", systemImage: "sparkles", value: Pane.learning) { LearningPane() }
        }
        .tint(Color.brand)
    }
}

/// What Auslese watches. Changes apply on their own; groups update in the background.
private struct ScanningPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                ScanConfigurationForm()
                Toggle(isOn: $model.downloadForAnalysis) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Download previews from iCloud for analysis")
                        Text("Photos fetches small previews of photos that are only in iCloud. They're analyzed on this Mac like everything else.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(24)
        }
        .frame(width: 640, height: 560)
    }
}

private struct LearningPane: View {
    @Environment(AppModel.self) private var model
    @State private var confirmingForget = false

    var body: some View {
        let learned = Signal.allCases.filter { model.preferences.emphasis($0) != .usual }
        let bias = model.preferences.groupingBias

        Form {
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
                    .buttonStyle(.glass)
                    .disabled(model.preferences.learnedGroups == 0)
            } header: {
                Label("What Auslese Has Learned", systemImage: "sparkles")
            }

            Section {
                Button("Forget Review History…", systemImage: "clock.arrow.circlepath") { confirmingForget = true }
                    .buttonStyle(.glass)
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

/// Opens Settings on the Scanning pane.
struct ConfigureScanningButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Configure Scanning", systemImage: "slider.horizontal.3") {
            UserDefaults.standard.set(SettingsView.Pane.scanning.rawValue, forKey: "settingsPane")
            openSettings()
        }
    }
}

#Preview("Settings") {
    SettingsView().environment(AppModel.preview())
}
