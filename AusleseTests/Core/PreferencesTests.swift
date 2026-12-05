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
    @Test func learnsWhatTheUserKeeps() {
        // The user keeps the higher-resolution photo even though it is less sharp.
        var preferences = Preferences()
        let members = [
            (asset: asset("big", at: 0, pixels: 8000), signals: signals(sharpness: 4)),
            (asset: asset("small", at: 1, pixels: 2000), signals: signals(sharpness: 5)),
        ]
        let features = Ranker.features(members)
        for _ in 0..<40 { preferences.learn(features: features, kept: [true, false]) }
        #expect(preferences.emphasis(.resolution) == .more)
        #expect(preferences.weights[Signal.sharpness.rawValue] < Signal.sharpness.prior)
        #expect(Ranker.rank(members, weights: preferences.weights)[0].id == "big")
        #expect(preferences.groupingBias > 0)
    }

    @Test func keepingEverythingTightensGrouping() {
        var preferences = Preferences()
        preferences.learn(features: [[0.5], [0.5]], kept: [true, true])
        #expect(preferences.groupingBias < 0)
        #expect(preferences.weights == Preferences().weights)
    }

    @Test func lowerPriorityLearnsLess() {
        let members = [
            (asset: asset("sharp", at: 0), signals: signals(sharpness: 6)),
            (asset: asset("soft", at: 1), signals: signals(sharpness: 4)),
        ]
        let features = Ranker.features(members)
        var normal = Preferences()
        var less = Preferences()
        normal.learn(features: features, kept: [true, false])
        less.learn(features: features, kept: [true, false], factors: Signal.allCases.map { $0 == .sharpness ? Priority.less.factor : 1 })
        let sharpness = Signal.sharpness.rawValue
        #expect(less.weights[sharpness] > Signal.sharpness.prior)
        #expect(less.weights[sharpness] < normal.weights[sharpness])
    }
}
