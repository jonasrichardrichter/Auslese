//
//  Preferences.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation

/// What Auslese has learned from the user's decisions. Stored locally in SwiftData.
nonisolated struct Preferences: Codable, Sendable, Equatable {
    var weights = Signal.allCases.map(\.prior)
    /// Added to the grouping threshold. Positive groups more eagerly.
    var groupingBias = 0.0
    var learnedGroups = 0
    /// 0…1: how much stricter misfires are judged (`Misfire.reason`). Rises each time a suggested one is kept.
    var misfireStrictness = 0.0

    static let maxBias = 0.08
    /// How strongly the weights stay near their priors: about two groups' worth of evidence.
    static let regularization = 2.0
    static let maxWeight = 4.0

    /// Counts a finished group and nudges grouping: kept everything means groups were too eager.
    mutating func learn(kept: [Bool]) {
        guard kept.contains(true) else { return }  // deleting a whole group says nothing about ranking
        learnedGroups += 1
        groupingBias =
            kept.contains(false)
            ? min(Self.maxBias, groupingBias + 0.005)
            : max(-Self.maxBias, groupingBias - 0.01)
    }

    /// Keeping a suggested misfire says the limits were too eager; deleting them all eases back a little.
    mutating func learn(misfires kept: [Bool]) {
        let kept = kept.count(where: \.self)
        misfireStrictness = kept > 0 ? min(1, misfireStrictness + 0.15 * Double(kept)) : max(0, misfireStrictness - 0.02)
    }

    /// Fits the weights to every finished group at once (`fit`), without the personal style.
    mutating func train(on examples: [Example]) { weights = Self.fit(examples).weights }

    enum Emphasis { case more, usual, less }

    func emphasis(_ signal: Signal) -> Emphasis {
        let weight = weights[signal.rawValue]
        // A signal that starts at 0 (when a photo was taken) matters once it has grown a clear weight of its own.
        guard signal.prior > 0 else { return weight > 0.25 ? .more : .usual }
        let ratio = weight / signal.prior
        return ratio > 1.25 ? .more : ratio < 0.8 ? .less : .usual
    }

    /// Signals the user's choices made matter more than the defaults: reasons worth explaining as learned.
    var learned: Set<Signal> { Set(Signal.allCases.filter { emphasis($0) == .more }) }
}

nonisolated extension Array where Element == Double {
    /// Features saved before a signal existed read as 0 for it: no difference, no evidence.
    subscript(safe index: Int) -> Double { indices.contains(index) ? self[index] : 0 }
}
