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
                    Label(.settingsGeneralPreselect, systemImage: "checkmark.circle")
                }
                .pickerStyle(.radioGroup)

                Toggle(isOn: $model.protectFavorites) {
                    Label {
                        Text(.settingsGeneralProtectFavorites)
                        Text(.settingsGeneralProtectFavoritesFooter)
                    } icon: {
                        Image(systemName: "heart.fill").foregroundStyle(.pink)
                    }
                }
            } header: {
                Label(.settingsGeneralSuggestions, systemImage: "wand.and.stars")
            } footer: {
                Text(.settingsGeneralSuggestionsFooter)
            }
        }
        .settingsPane()
    }
}

#Preview("General") {
    GeneralPane().environment(AppModel.preview())
}
