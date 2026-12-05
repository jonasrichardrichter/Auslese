//
//  LearningPane.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// What Auslese learned from finished groups, in words.
struct LearningPane: View {
    @Environment(AppModel.self) private var model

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
                }
            } header: {
                Label("What Auslese Has Learned", systemImage: "sparkles")
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    if model.preferences.learnedGroups > 0 {
                        Text("Based on \(model.preferences.learnedGroups.formatted()) finished groups.")
                    }
                    Spacer()
                    Button("Reset Learning", systemImage: "arrow.counterclockwise", action: model.resetLearning)
                        .buttonStyle(.glass)
                        .disabled(model.preferences.learnedGroups == 0)
                }
            }
        }
        .settingsPane()
    }
}

#Preview("Learning") {
    LearningPane().environment(AppModel.preview())
}
