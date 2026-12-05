//
//  GeneralPane.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// How Auslese suggests: what starts out as kept.
struct GeneralPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Picker(selection: $model.keepSuggestion) {
                    ForEach(AppModel.KeepSuggestion.allCases) { suggestion in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(suggestion.title)
                            Text(suggestion.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        .tag(suggestion)
                    }
                } label: {
                    Label("Pre-select to keep", systemImage: "checkmark.circle")
                }
                .pickerStyle(.radioGroup)

                Toggle(isOn: $model.protectFavorites) {
                    Label {
                        Text("Always keep favorites")
                        Text("Favorites are never suggested for deletion. You can still delete one yourself.")
                    } icon: {
                        Image(systemName: "heart.fill").foregroundStyle(.pink)
                    }
                }
            } header: {
                Label("Suggestions", systemImage: "wand.and.stars")
            } footer: {
                Text("Suggestions only pre-select. Nothing leaves your library until you confirm it.")
            }
        }
        .settingsPane()
    }
}

#Preview("General") {
    GeneralPane().environment(AppModel.preview())
}
