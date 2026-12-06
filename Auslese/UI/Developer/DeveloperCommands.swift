//
//  DeveloperCommands.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 06.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

#if DEBUG
    import SwiftUI

    /// Debug builds only: the Developer menu, with the test run, the Developer window and actions for bug fixing.
    /// Nothing here ships, so its words are English and verbatim, never in the string catalog.
    struct DeveloperCommands: Commands {
        static let window = "developer"
        /// Saved per environment (`AppModel.defaults`), so a mock run never changes the real library's test run.
        static let testRunKey = "AusleseTestRun"

        let model: AppModel
        @Environment(\.openWindow) private var openWindow

        var body: some Commands {
            CommandMenu(Text(verbatim: "Developer")) {
                Toggle(isOn: Binding(get: { model.isTestRun }, set: setTestRun)) {
                    Text(verbatim: "Test Run: Keep Every Photo, Record Choices")
                }
                Button {
                    openWindow(id: Self.window)
                } label: {
                    Text(verbatim: "Developer Window")
                }
                Divider()
                Button(action: revealLibrary) { Text(verbatim: "Reveal Library and Recorded Choices") }
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([LogFile.shared.current])
                } label: {
                    Text(verbatim: "Reveal Log File")
                }
                Button(action: copySignals) { Text(verbatim: "Copy Current Group as JSON") }
                    .disabled(model.currentGroup == nil)
                Divider()
                Group {
                    Button(action: model.scan) { Text(verbatim: "Rescan Library") }
                    Button(action: reanalyze) { Text(verbatim: "Re-analyze Every Photo") }
                }
                .disabled(model.confirming || model.store == nil)
            }
        }

        private func setTestRun(_ on: Bool) {
            model.isTestRun = on
            AppModel.defaults.set(on, forKey: Self.testRunKey)
            Log.app.notice("Test run \(on ? "on" : "off")")
        }

        private func revealLibrary() {
            let files = [model.store?.libraryFile, model.store?.choicesFile].compactMap { $0 }
            NSWorkspace.shared.activateFileViewerSelecting(files.filter { FileManager.default.fileExists(atPath: $0.path) })
        }

        /// The current group's photos with their score, standing and raw signals, to paste into a bug report.
        private func copySignals() {
            struct Photo: Encodable {
                let id: String, score: Double, standing: Standing, keep: Bool, signals: QualitySignals?
            }
            guard let group = model.currentGroup else { return }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
            let photos = group.photos.map {
                Photo(id: $0.id, score: $0.score, standing: $0.standing, keep: model.keeps($0.id, in: group), signals: model.analyses[$0.id]?.signals)
            }
            guard let data = try? encoder.encode(photos), let json = String(bytes: data, encoding: .utf8) else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("\(group.kind.rawValue) \(group.id)\n" + json, forType: .string)
        }

        /// Drops the analysis cache and scans again, so every photo goes through the current `Analyzer`.
        private func reanalyze() {
            guard let store = model.store else { return }
            Task {
                await store.removeAnalyses(Set(await store.analyzedIDs()))
                model.scan()
            }
        }
    }
#endif
