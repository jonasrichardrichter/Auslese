//
//  PreferencesTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import Testing

@testable import Auslese

struct PreferencesTests {
    @Test @MainActor func learnsWhatTheUserKeeps() {
        // The user keeps the higher-resolution photo even though it is less sharp, group after group.
        var preferences = Preferences()
        let members = [
            (asset: asset("big", at: 0, pixels: 8000), signals: signals(sharpness: 4)),
            (asset: asset("small", at: 1, pixels: 2000), signals: signals(sharpness: 5)),
        ]
        let example = Example(features: Ranker.features(members), kept: [true, false], prints: [])
        preferences.train(on: Array(repeating: example, count: 40))
        #expect(preferences.emphasis(.resolution) == .more)
        #expect(preferences.weights[Signal.sharpness.rawValue] < Signal.sharpness.prior)
        let best = Ranker.rank(members, weights: preferences.weights)[0]
        #expect(best.id == "big")
        // The reason is explained as learned, for VoiceOver too.
        #expect(preferences.learned == [.resolution])
        #expect(best.spokenDescription(rank: 1, of: 2, keep: true, learned: preferences.learned).hasSuffix(best.learnedExplanation(.resolution)))
    }

    /// When a photo was taken starts out not counting at all; a user who keeps the later shot teaches it.
    @Test func aSignalStartingAtZeroCanBeLearned() {
        var preferences = Preferences()
        #expect(preferences.emphasis(.recency) == .usual && !preferences.learned.contains(.recency))
        let members = [(asset: asset("later", at: 300), signals: signals()), (asset: asset("earlier", at: 0), signals: signals())]
        preferences.train(on: Array(repeating: Example(features: Ranker.features(members), kept: [true, false], prints: []), count: 40))
        #expect(preferences.emphasis(.recency) == .more && preferences.learned.contains(.recency))
    }

    @Test func groupingFollowsWhatWasKept() {
        var eager = Preferences()
        eager.learn(kept: [true, false])
        #expect(eager.groupingBias > 0 && eager.learnedGroups == 1)

        var tight = Preferences()
        tight.learn(kept: [true, true])
        tight.learn(kept: [false, false])  // deleting a whole group says nothing
        #expect(tight.groupingBias < 0 && tight.learnedGroups == 1)
        #expect(tight.weights == Preferences().weights)
    }

    @Test func fewGroupsStayNearThePriorsAndOldFeaturesStillCount() {
        let members = [
            (asset: asset("sharp", at: 0), signals: signals(sharpness: 6)),
            (asset: asset("soft", at: 1), signals: signals(sharpness: 4)),
        ]
        var features = Ranker.features(members)
        features = features.map { Array($0.dropLast()) }  // saved before the newest signal existed
        var preferences = Preferences()
        preferences.train(on: [Example(features: features, kept: [true, false], prints: [])])
        let sharpness = preferences.weights[Signal.sharpness.rawValue]
        #expect(sharpness > Signal.sharpness.prior && sharpness < Signal.sharpness.prior * 1.5)
    }

    /// A group the user corrected says more than one accepted as it was.
    @Test func correctionsCountDouble() {
        let members = [
            (asset: asset("big", at: 0, pixels: 8000), signals: signals()), (asset: asset("small", at: 1, pixels: 2000), signals: signals()),
        ]
        let accepted = Example(features: Ranker.features(members), kept: [true, false], prints: [])
        var corrected = accepted
        corrected.corrected = true
        let resolution = { (example: Example) in Preferences.fit([example]).weights[Signal.resolution.rawValue] }
        #expect(resolution(corrected) > resolution(accepted) && resolution(accepted) > Signal.resolution.prior)
    }

    @Test func personalStyleLearnsWhatSetsKeptPhotosApart() async throws {
        // Scenes differ a lot; within each, the kept shot leans one way in embedding space. Named signals don't differ.
        func print(scene: Int, lean: Float) -> [Float] {
            (0..<16).map { d in Float((scene * 7 + d * 3) % 5) - 2 + (d < 8 ? lean : -lean) * 0.2 }
        }
        let examples = (0..<StyleModel.minimumGroups).map {
            Example(features: [[], []], kept: [true, false], prints: [print(scene: $0, lean: 1), print(scene: $0, lean: -1)])
        }
        #expect(await Preferences().fitted(to: Array(examples.dropLast())).style == nil)

        let (weights, style) = await Preferences().fitted(to: examples)
        let model = try #require(style)
        #expect(model.groups == StyleModel.minimumGroups)
        #expect(weights == Preferences().weights)  // nothing named differed
        // A scene never reviewed: the shot leaning the kept way scores clearly higher.
        let scores = model.scores([print(scene: 99, lean: 1), print(scene: 99, lean: -1)])
        #expect(scores[0] - scores[1] > 0.5)
    }

    @Test func agreementCountsTheLatestGroupsAndTheOnesBefore() {
        let groups = (0..<70).map { Example(features: [], kept: [true, false], prints: [], corrected: $0 < 15) }
        let (latest, before) = Agreement.recent(groups)
        #expect(latest == Agreement(agreed: 50, groups: 50))
        #expect(before == Agreement(agreed: 5, groups: 20))
    }
}
