//
//  ReviewCommands.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// Every shortcut lives in the menu bar, so it works regardless of focus and stays discoverable.
struct ReviewCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(.menuAbout) { openWindow(id: "about") }
        }

        CommandGroup(replacing: .newItem) {}  // no documents; scanning is configured in Settings

        CommandGroup(replacing: .undoRedo) {
            // Not while the confirmation is open: it shows what Delete removes, and undo or redo would change that.
            Group {
                Button(model.undoTitle ?? String(localized: .menuUndo), action: model.undo)
                    .keyboardShortcut("z")
                    .disabled(model.undoTitle == nil)
                Button(model.redoTitle ?? String(localized: .menuRedo), action: model.redo)
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(model.redoTitle == nil)
            }
            .disabled(model.confirming)
        }

        CommandGroup(after: .help) {
            Button(.onboardingWelcomeTitle) { model.settings.hasCompletedOnboarding = false }
                .disabled(model.confirming)
            Button(.menuExportLogs) { model.exportingLogs = true }
        }

        CommandGroup(before: .toolbar) {
            Button(.menuGrid) { model.layout = .grid }.keyboardShortcut("1")
            Button(.menuCompare) { model.layout = .compare }.keyboardShortcut("2")
            Divider()
            Group {
                Button(.menuZoomIn) { model.zoom.zoom(to: model.zoom.scale * 2) }.keyboardShortcut("+")
                Button(.menuZoomOut) { model.zoom.zoom(to: model.zoom.scale / 2) }.keyboardShortcut("-")
                Button(.menuZoomToFit) { model.zoom = Zoom() }.keyboardShortcut("0")
            }
            .disabled(model.layout != .compare || !model.canReview)
            Divider()
            Picker(.groupFilterLabel, selection: Bindable(model).settings.groupFilter) {
                ForEach(AppSettings.GroupFilter.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            Divider()
        }

        CommandMenu(.menuReview) {
            Group {
                Button(.actionKeep) { model.setKeep(true) }.keyboardShortcut("k", modifiers: [])
                Button(.actionDelete) { model.setKeep(false) }.keyboardShortcut("d", modifiers: [])
                Button(.menuDoneNextGroup) { model.accept() }.keyboardShortcut(.return, modifiers: [])
                Button(.menuResetGroup) { model.reset() }.keyboardShortcut("r", modifiers: [])
                Divider()
                Button(.menuPreviousPhoto) { model.movePhoto(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
                Button(.menuNextPhoto) { model.movePhoto(1) }.keyboardShortcut(.rightArrow, modifiers: [])
                Button(.menuPreviousGroup) { model.moveGroup(-1) }.keyboardShortcut(.upArrow, modifiers: [])
                Button(.actionNextGroup) { model.moveGroup(1) }.keyboardShortcut(.downArrow, modifiers: [])
                Divider()
                Button(model.inspecting ? .menuCloseInspector : .actionInspect) { model.inspecting.toggle() }
                    .keyboardShortcut(.space, modifiers: [])
            }
            .disabled(!model.canReview)
            Divider()
            Button(.menuReviewDeletions) { model.confirming = true }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(!model.hasStagedDecisions || model.confirming)
        }
    }
}
