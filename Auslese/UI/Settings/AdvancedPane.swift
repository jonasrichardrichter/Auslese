//
//  AdvancedPane.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// Logs for bug reports and resets.
struct AdvancedPane: View {
    @Environment(AppModel.self) private var model
    @State private var exportingLogs = false
    @State private var confirmingForget = false

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    Button("Export Logs…", systemImage: "square.and.arrow.up") { exportingLogs = true }
                        .buttonStyle(.glass)
                } label: {
                    Label {
                        Text("Logs")
                        Text("Attach them to a bug report. They hold counts, timings and errors, never photos, names or places.")
                    } icon: {
                        Image(systemName: "doc.text.magnifyingglass")
                    }
                }
            } header: {
                Label("Troubleshooting", systemImage: "stethoscope")
            }

            Section {
                LabeledContent {
                    Button("Forget…", role: .destructive) { confirmingForget = true }
                        .buttonStyle(.glass)
                } label: {
                    Label {
                        Text("Review history")
                        Text("Photos you've already reviewed will be suggested again. Nothing in Photos changes.")
                    } icon: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                }
            } header: {
                Label("Reset", systemImage: "arrow.counterclockwise")
            }
        }
        .settingsPane()
        .logExporter(isPresented: $exportingLogs)
        .confirmationDialog("Forget your review history?", isPresented: $confirmingForget) {
            Button("Forget", role: .destructive, action: model.forgetHistory)
        } message: {
            Text("Staged choices that haven't been applied yet are discarded too.")
        }
    }
}

#Preview("Advanced") {
    AdvancedPane().environment(AppModel.preview())
}
