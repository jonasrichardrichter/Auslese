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
                    Text(.settingsLearningEmpty)
                        .foregroundStyle(.secondary)
                } else {
                    if learned.isEmpty {
                        Text(.settingsLearningMatchesDefaults).foregroundStyle(.secondary)
                    }
                    ForEach(learned) { signal in
                        let emphasis = model.preferences.emphasis(signal)
                        LabeledContent {
                            Label(emphasis.title, systemImage: emphasis == .more ? "arrow.up" : "arrow.down")
                                .foregroundStyle(emphasis == .more ? Color.green : Color.orange)
                        } label: {
                            Label(signal.title, systemImage: signal.symbol)
                        }
                    }
                    LabeledContent {
                        if let style = model.style {
                            Text(.settingsLearningStyleActive(count: style.photos))
                        } else {
                            Text(.settingsLearningStyleWaiting(count: max(1, StyleModel.minimumGroups - model.styleGroups)))
                        }
                    } label: {
                        Label(.settingsLearningStyle, systemImage: Signal.style.symbol)
                    }
                    if abs(bias) > 0.02 {
                        LabeledContent {
                            Text(bias > 0 ? .settingsLearningGroupsMore : .settingsLearningGroupsLess)
                        } label: {
                            Label(.groupingHeader, systemImage: "square.stack.3d.up")
                        }
                    }
                }
            } header: {
                Label(.settingsLearningHeader, systemImage: "sparkles")
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    if model.preferences.learnedGroups > 0 {
                        Text(.settingsLearningBasedOn(count: model.preferences.learnedGroups))
                    }
                    Spacer()
                    Button(.settingsLearningReset, systemImage: "arrow.counterclockwise", action: model.resetLearning)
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
