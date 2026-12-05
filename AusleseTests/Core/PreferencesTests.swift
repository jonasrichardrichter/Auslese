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
    private let normal = Signal.allCases.map { _ in Priority.normal.factor }

    @Test @MainActor func learnsWhatTheUserKeeps() {
        // The user keeps the higher-resolution photo even though it is less sharp, group after group.
        var preferences = Preferences()
        let members = [
            (asset: asset("big", at: 0, pixels: 8000), signals: signals(sharpness: 4)),
            (asset: asset("small", at: 1, pixels: 2000), signals: signals(sharpness: 5)),
        ]
        let example = Example(features: Ranker.features(members), kept: [true, false], prints: [])
        preferences.train(on: Array(repeating: example, count: 40), factors: normal)
        #expect(preferences.emphasis(.resolution) == .more)
        #expect(preferences.weights[Signal.sharpness.rawValue] < Signal.sharpness.prior)
        let best = Ranker.rank(members, weights: preferences.weights)[0]
        #expect(best.id == "big")
        // The reason is explained as learned, for VoiceOver too.
        #expect(preferences.learned == [.resolution])
        #expect(best.spokenDescription(rank: 1, of: 2, keep: true, learned: preferences.learned).hasSuffix(best.learnedExplanation(.resolution)))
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
        preferences.train(on: [Example(features: features, kept: [true, false], prints: [])], factors: normal)
        let sharpness = preferences.weights[Signal.sharpness.rawValue]
        #expect(sharpness > Signal.sharpness.prior && sharpness < Signal.sharpness.prior * 1.5)
    }

    @Test func lowerPriorityLearnsLess() {
        let members = [
            (asset: asset("sharp", at: 0), signals: signals(sharpness: 6)),
            (asset: asset("soft", at: 1), signals: signals(sharpness: 4)),
        ]
        let example = Example(features: Ranker.features(members), kept: [true, false], prints: [])
        var normal = Preferences()
        var less = Preferences()
        normal.train(on: [example], factors: self.normal)
        less.train(on: [example], factors: Signal.allCases.map { $0 == .sharpness ? Priority.less.factor : 1 })
        let sharpness = Signal.sharpness.rawValue
        #expect(less.weights[sharpness] > Signal.sharpness.prior)
        #expect(less.weights[sharpness] < normal.weights[sharpness])
    }

    @Test func personalStyleLearnsWhatKeptPhotosLookLike() async throws {
        // Kept photos lean one way in embedding space, deleted ones the other, with some noise.
        func print(_ side: Float, _ seed: Int) -> [Float] {
            (0..<16).map { d in (d < 8 ? side : -side) + Float((seed * 7 + d * 3) % 5) * 0.1 - 0.2 }
        }
        let examples = (0..<24).map { Example(features: [], kept: [true, false], prints: [print(1, $0), print(-1, $0)]) }
        #expect(try await StyleModel.train(on: Array(examples.prefix(StyleModel.minimumGroups - 1))) == nil)

        let style = try #require(try await StyleModel.train(on: examples))
        #expect(style.photos == 48)
        let scores = try await style.scores([print(1, 99), print(-1, 99)])
        #expect(scores[0] > 0.7 && scores[1] < 0.3)
    }
}
