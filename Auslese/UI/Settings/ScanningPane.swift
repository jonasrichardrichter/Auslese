//
//  ScanningPane.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// What Auslese watches, as a grouped form like every other pane. Changes apply on their own;
/// groups update in the background.
struct ScanningPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let smart = model.collections.filter(\.isSmart)
        let albums = model.collections.filter { !$0.isSmart }
        Form {
            Section {
                Picker(selection: $model.settings.collectionID) {
                    Label(.scanOptionsAllPhotos, systemImage: "photo.on.rectangle.angled").tag(String?.none)
                    if !smart.isEmpty { Divider() }
                    ForEach(smart) { Label($0.title, systemImage: $0.symbol).tag(Optional($0.id)) }
                    if !albums.isEmpty { Divider() }
                    ForEach(albums) { Label($0.title, systemImage: $0.symbol).tag(Optional($0.id)) }
                } label: {
                    Label(.scanOptionsSectionPhotos, systemImage: "photo.on.rectangle")
                }

                Picker(selection: $model.settings.dateRange.animation(.snappy)) {
                    ForEach(AppSettings.DateRange.allCases) { Text($0.title).tag($0) }
                } label: {
                    Label(.scanOptionsSectionTime, systemImage: "calendar")
                }
                if model.settings.dateRange == .custom {
                    DatePicker(.scanOptionsDateFrom, selection: $model.settings.customStart, displayedComponents: .date)
                    DatePicker(
                        .scanOptionsDateTo, selection: $model.settings.customEnd, in: model.settings.customStart..., displayedComponents: .date)
                }

                Picker(selection: $model.settings.grouping) {
                    ForEach(GroupingMode.allCases) { mode in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mode.title)
                            Text(mode.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        .tag(mode)
                    }
                } label: {
                    Label(.groupingHeader, systemImage: "square.stack.3d.up")
                }
                .pickerStyle(.radioGroup)
            } header: {
                Label(.settingsScanningHeader, systemImage: "sparkle.magnifyingglass")
            } footer: {
                Text(.settingsScanningFooter)
            }

            Section {
                Toggle(isOn: $model.settings.downloadForAnalysis) {
                    Label {
                        Text(.settingsScanningDownloadPreviews)
                        Text(.settingsScanningDownloadPreviewsFooter)
                    } icon: {
                        Image(systemName: "icloud.and.arrow.down")
                    }
                }

                Toggle(isOn: $model.settings.findMisfires) {
                    Label {
                        Text(.settingsScanningFindMisfires)
                        Text(.settingsScanningFindMisfiresFooter)
                    } icon: {
                        Image(systemName: GroupKind.misfire.symbol)
                    }
                }
            } header: {
                Label(.settingsScanningOptions, systemImage: "switch.2")
            }
        }
        .settingsPane()
    }
}

#Preview("Scanning") {
    ScanningPane().environment(AppModel.preview())
}

#Preview("Scanning, custom range") {
    let model = AppModel.preview()
    model.settings.dateRange = .custom
    return ScanningPane().environment(model)
}
