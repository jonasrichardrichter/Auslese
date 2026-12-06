//
//  GeneralPane.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// How Auslese suggests (what starts out as kept) and where deleted photos go.
struct GeneralPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Picker(selection: $model.settings.keepSuggestion) {
                    ForEach(AppSettings.KeepSuggestion.allCases) { suggestion in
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

                Toggle(isOn: $model.settings.protectFavorites) {
                    Label {
                        Text(.settingsGeneralProtectFavorites)
                        Text(.settingsGeneralProtectFavoritesFooter)
                    } icon: {
                        Image(systemName: "heart.fill").foregroundStyle(.pink)
                    }
                }

                Toggle(isOn: $model.settings.keepFun) {
                    Label {
                        Text(.settingsGeneralKeepFun)
                        Text(.settingsGeneralKeepFunFooter)
                    } icon: {
                        // As wide as the other icons, so the text lines up.
                        Image(systemName: "party.popper.fill").foregroundStyle(.orange).frame(width: 16)
                    }
                }

                Toggle(isOn: $model.settings.keepBrackets) {
                    Label {
                        Text(.settingsGeneralKeepBrackets)
                        Text(.settingsGeneralKeepBracketsFooter)
                    } icon: {
                        Image(systemName: GroupKind.bracket.symbol).foregroundStyle(.teal).frame(width: 16)
                    }
                }
            } header: {
                Label(.settingsGeneralSuggestions, systemImage: "lightbulb")  // the wand is the personal style's
            } footer: {
                Text(.settingsGeneralSuggestionsFooter)
            }

            Section {
                Picker(selection: $model.settings.removalTarget) {
                    ForEach(AppSettings.RemovalTarget.allCases) { target in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(target.title)
                            Text(target.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        .tag(target)
                    }
                } label: {
                    Label(.settingsGeneralRemoval, systemImage: "trash")
                }
                .pickerStyle(.radioGroup)
            } header: {
                Label(.settingsGeneralDeleting, systemImage: "tray.full")
            }
        }
        .settingsPane()
    }
}

#Preview("General") {
    GeneralPane().environment(AppModel.preview())
}
