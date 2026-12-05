//
//  PrioritiesPane.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// The user's say in ranking: per signal less, normal or more. Learning builds on top.
struct PrioritiesPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section {
                ForEach(Signal.allCases) { signal in
                    LabeledContent {
                        Picker(signal.title, selection: priority(signal)) {
                            ForEach(Priority.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    } label: {
                        Label(signal.title, systemImage: signal.symbol)
                    }
                }
            } header: {
                Label("What Matters to You", systemImage: "slider.horizontal.3")
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Auslese starts from these and keeps learning from the groups you finish.")
                    Spacer()
                    Button("Reset", systemImage: "arrow.counterclockwise") { model.priorities = [:] }
                        .buttonStyle(.glass)
                        .disabled(model.priorities.values.allSatisfy { $0 == .normal })
                }
            }
        }
        .settingsPane()
    }

    private func priority(_ signal: Signal) -> Binding<Priority> {
        Binding {
            model.priorities[signal] ?? .normal
        } set: {
            model.priorities[signal] = $0
        }
    }
}

#Preview("Priorities") {
    PrioritiesPane().environment(AppModel.preview())
}
