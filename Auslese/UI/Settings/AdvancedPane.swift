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
                    Button(.menuExportLogs, systemImage: "square.and.arrow.up") { exportingLogs = true }
                        .buttonStyle(.glass)
                } label: {
                    Label {
                        Text(.settingsAdvancedLogs)
                        Text(.settingsAdvancedLogsFooter)
                    } icon: {
                        Image(systemName: "doc.text.magnifyingglass")
                    }
                }
            } header: {
                Label(.settingsAdvancedTroubleshooting, systemImage: "stethoscope")
            }

            Section {
                LabeledContent {
                    Button(.actionForgetEllipsis, role: .destructive) { confirmingForget = true }
                        .buttonStyle(.glass)
                } label: {
                    Label {
                        Text(.settingsAdvancedHistory)
                        Text(.settingsAdvancedForgetMessage)
                    } icon: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                }
            } header: {
                Label(.actionReset, systemImage: "arrow.counterclockwise")
            }
        }
        .settingsPane()
        .logExporter(isPresented: $exportingLogs)
        .confirmationDialog(.settingsAdvancedForgetTitle, isPresented: $confirmingForget) {
            Button(.actionForget, role: .destructive, action: model.forgetHistory)
        } message: {
            Text(.settingsAdvancedForgetFooter)
        }
    }
}

#Preview("Advanced") {
    AdvancedPane().environment(AppModel.preview())
}
