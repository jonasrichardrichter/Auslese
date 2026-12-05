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
            Button("About Auslese") { openWindow(id: "about") }
        }

        CommandGroup(replacing: .newItem) {}  // no documents; scanning is configured in Settings

        CommandGroup(replacing: .undoRedo) {
            Button("Undo") { model.undoManager.undo() }.keyboardShortcut("z")
            Button("Redo") { model.undoManager.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
        }

        CommandGroup(after: .help) {
            Button("Welcome to Auslese") { model.hasCompletedOnboarding = false }
                .disabled(model.confirming)
            Button("Export Logs…") { model.exportingLogs = true }
        }

        CommandGroup(before: .toolbar) {
            Button("Grid") { model.layout = .grid }.keyboardShortcut("1")
            Button("Compare") { model.layout = .compare }.keyboardShortcut("2")
            Divider()
        }

        CommandMenu("Review") {
            Group {
                Button("Keep") { model.setKeep(true) }.keyboardShortcut("k", modifiers: [])
                Button("Delete") { model.setKeep(false) }.keyboardShortcut("d", modifiers: [])
                Button("Done, Next Group") { model.accept() }.keyboardShortcut(.return, modifiers: [])
                Button("Reset Group") { model.reset() }.keyboardShortcut("r", modifiers: [])
                Divider()
                Button("Previous Photo") { model.movePhoto(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("Next Photo") { model.movePhoto(1) }.keyboardShortcut(.rightArrow, modifiers: [])
                Button("Previous Group") { model.moveGroup(-1) }.keyboardShortcut(.upArrow, modifiers: [])
                Button("Next Group") { model.moveGroup(1) }.keyboardShortcut(.downArrow, modifiers: [])
                Divider()
                Button(model.inspecting ? "Close Inspector" : "Inspect") { model.inspecting.toggle() }
                    .keyboardShortcut(.space, modifiers: [])
            }
            .disabled(!model.canReview)
            Divider()
            Button("Review Deletions…") { model.confirming = true }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(!model.hasStagedDecisions || model.confirming)
        }
    }
}
