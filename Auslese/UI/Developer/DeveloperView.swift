//
//  DeveloperView.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 06.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

#if DEBUG
    import SwiftUI

    /// Debug builds only, next to the main window (Developer → Developer Window): what the app knows right now, for
    /// development and bug fixing. Every value can be selected and copied.
    struct DeveloperView: View {
        /// What only the store knows, read again after every confirmation.
        private struct Stored {
            var cached = 0, examples = 0, cleanups = 0
            var choices: [Choice] = []
        }

        @Environment(AppModel.self) private var model
        @State private var stored = Stored()

        var body: some View {
            let decisions = model.decisions.values
            Form {
                Section {
                    let info = Bundle.main.infoDictionary
                    row("Version", "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?")), Debug")
                    row("Source", "\(type(of: model.source))\(model.source is MockSource ? ", \(MockSource.launchCount) photos" : "")")
                    row("Access", model.access.rawValue)
                    row("Analyzer", "version \(Analyzer.version)")
                    row(
                        "Scan",
                        model.progress.map { "\($0.done) of \($0.total)\($0.downloading ? ", iCloud previews" : "")" }
                            ?? (model.isUpdating ? "reading" : "idle"))
                } header: {
                    header("App")
                }

                Section {
                    row("Test run", model.isTestRun ? "on: confirming keeps every photo" : "off")
                    row("All groups recorded", agreement(stored.choices))
                    row("Photo groups recorded", agreement(stored.choices.filter(\.kind.teaches)))
                } header: {
                    header("Test Run")
                }

                Section {
                    row("Photos", "\(model.assets.count) in scope, \(model.analyses.count) analyzed, \(stored.cached) cached")
                    row("Not analyzed", "\(model.skippedInCloud) only in iCloud")
                    row("Groups", "\(model.groups.count), \(model.reviewedCount) reviewed, \(model.groups.count(where: \.isCloseCall)) close calls")
                    ForEach(GroupKind.allCases, id: \.self) { kind in
                        let groups = model.groups.filter { $0.kind == kind }
                        row("    \(kind.rawValue)", "\(groups.count) groups, \(groups.reduce(0) { $0 + $1.photos.count }) photos")
                    }
                    let staged = "\(decisions.count { !$0.committed && $0.keep }) keep and \(model.pendingRemoval.count) delete staged"
                    row("Decisions", "\(staged), \(decisions.count(where: \.committed)) applied")
                } header: {
                    header("Library")
                }

                Section {
                    let preferences = model.preferences
                    row("Learned from", "\(preferences.learnedGroups) groups, \(stored.examples) examples stored, \(stored.cleanups) cleanups")
                    row(
                        "Personal style",
                        model.style.map { "active, from \($0.groups) groups" }
                            ?? "waiting, \(model.styleGroups) of \(StyleModel.minimumGroups) groups")
                    let (latest, before) = model.agreement
                    row("Kept the suggestion", "\(latest.agreed) of \(latest.groups), before \(before.agreed) of \(before.groups)")
                    row("Grouping bias", preferences.groupingBias.formatted(.number.precision(.fractionLength(3))))
                    row("Misfire strictness", preferences.misfireStrictness.formatted(.number.precision(.fractionLength(2))))
                    ForEach(Signal.allCases) { signal in
                        let weight = preferences.weights[signal.rawValue]
                        row("    \(signal)", "\(weight.formatted(.number.precision(.fractionLength(2)))), prior \(signal.prior.formatted())")
                    }
                } header: {
                    header("Learning")
                }

                if let group = model.currentGroup {
                    Section {
                        row("Group", "\(group.kind.rawValue), \(group.id)")
                        ForEach(group.photos) { photo in
                            let reasons = photo.reasons.map { "\($0.signal)" }.joined(separator: ", ")
                            let verdict = model.keeps(photo.id, in: group) ? "keep" : "delete"
                            let score = photo.score.formatted(.number.precision(.fractionLength(2)))
                            row(
                                photo.id,
                                "\(score), \(photo.standing.rawValue)\(photo.isFun ? ", fun" : ""), \(verdict)\(reasons.isEmpty ? "" : ": \(reasons)")"
                            )
                        }
                    } header: {
                        header("Current Group")
                    }
                }
            }
            .formStyle(.grouped)
            .frame(minWidth: 460, idealWidth: 560, minHeight: 400, idealHeight: 720)
            .task(id: decisions.count(where: \.committed)) { await load() }
        }

        private func load() async {
            guard let store = model.store else { return }
            stored = Stored(
                cached: await store.analyzedIDs().count, examples: await store.examples().count, cleanups: await store.cleanups().count,
                choices: await store.choices())
        }

        /// How many recorded groups kept exactly what Auslese suggested: the test run's goal is 95 %.
        private func agreement(_ choices: [Choice]) -> String {
            guard !choices.isEmpty else { return "none yet" }
            let agreed = choices.count { $0.photos.allSatisfy { $0.suggested == $0.kept } }
            let share = (Double(agreed) / Double(choices.count)).formatted(.percent.precision(.fractionLength(1)))
            return "\(agreed) of \(choices.count) as suggested, \(share)"
        }

        private func row(_ title: String, _ value: String) -> some View {
            LabeledContent {
                Text(verbatim: value).monospacedDigit().textSelection(.enabled)
            } label: {
                Text(verbatim: title).textSelection(.enabled)
            }
        }

        private func header(_ title: String) -> some View { Text(verbatim: title) }
    }

    #Preview("Developer", traits: .fixedLayout(width: 560, height: 720)) {
        DeveloperView().environment(AppModel.preview(learned: true))
    }
#endif
