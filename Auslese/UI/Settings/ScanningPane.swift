//
//  ScanningPane.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// What Auslese watches. Changes apply on their own; groups update in the background.
struct ScanningPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                ScanConfigurationForm()
                Form {
                    Section {
                        Toggle(isOn: $model.skipScreenshots) {
                            Label {
                                Text("Skip screenshots")
                                Text("Screenshots are left out of scanning and never grouped.")
                            } icon: {
                                Image(systemName: "camera.viewfinder")
                            }
                        }
                        Toggle(isOn: $model.downloadForAnalysis) {
                            Label {
                                Text("Download previews from iCloud for analysis")
                                Text(
                                    "Photos fetches small previews of photos that are only in iCloud. They're analyzed on this Mac like everything else."
                                )
                            } icon: {
                                Image(systemName: "icloud.and.arrow.down")
                            }
                        }
                    } header: {
                        Label("Options", systemImage: "switch.2")
                            .font(.headline.width(.expanded))
                            .foregroundStyle(Color.brand)
                    }
                }
                .formStyle(.grouped)
                .scrollDisabled(true)
                .padding(.horizontal, -20)  // the grouped form's own inset; align with the cards
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(24)
        }
        .frame(width: 700, height: 640)  // wider than the forms: three cards per row with room for their text
    }
}

#Preview("Scanning") {
    ScanningPane().environment(AppModel.preview())
}
