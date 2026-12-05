//
//  SettingsView.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// Settings in the macOS style: one toolbar tab per topic, grouped forms, changes apply immediately.
struct SettingsView: View {
    enum Pane: String { case general, scanning, priorities, learning, advanced }

    /// Shared with `ConfigureScanningButton`, which opens Settings on the Scanning pane.
    @AppStorage("settingsPane") private var pane = Pane.general

    var body: some View {
        TabView(selection: $pane) {
            Tab(.settingsPaneGeneral, systemImage: "gearshape", value: Pane.general) { GeneralPane() }
            Tab(.settingsPaneScanning, systemImage: "sparkle.magnifyingglass", value: Pane.scanning) { ScanningPane() }
            Tab(.settingsPanePriorities, systemImage: "slider.horizontal.3", value: Pane.priorities) { PrioritiesPane() }
            Tab(.settingsPaneLearning, systemImage: "sparkles", value: Pane.learning) { LearningPane() }
            Tab(.settingsPaneAdvanced, systemImage: "wrench.and.screwdriver", value: Pane.advanced) { AdvancedPane() }
        }
        .tint(Color.brand)
    }
}

extension View {
    /// The shared look of a settings pane: a grouped form at one fixed size, so the window keeps
    /// its size when switching tabs; a pane taller than that scrolls.
    func settingsPane() -> some View {
        formStyle(.grouped)
            .frame(width: SettingsView.paneSize.width, height: SettingsView.paneSize.height)
    }
}

extension SettingsView {
    static let paneSize = CGSize(width: 620, height: 560)
}

/// Opens Settings on the Scanning pane.
struct ConfigureScanningButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button(.onboardingConfigureTitle, systemImage: "slider.horizontal.3") {
            UserDefaults.standard.set(SettingsView.Pane.scanning.rawValue, forKey: "settingsPane")
            openSettings()
        }
    }
}

#Preview("Settings") {
    SettingsView().environment(AppModel.preview())
}

#Preview("Configure Scanning button") {
    ConfigureScanningButton().padding()
}
