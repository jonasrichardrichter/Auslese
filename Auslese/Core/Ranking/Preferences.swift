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

    /// Fits the weights to every finished group at once: pairwise logistic (Bradley–Terry) regression in
    /// which each kept photo should outscore each deleted one, pulled toward the priors so a few groups
    /// can't dominate. Each group counts once, however many pairs it has.
    mutating func train(on examples: [Example]) {
        let priors = Signal.allCases.map(\.prior)
        var pairs: [(x: [Double], weight: Double)] = []
        for example in examples {
            let keep = example.kept.indices.filter { example.kept[$0] }
            let drop = example.kept.indices.filter { !example.kept[$0] }
            for k in keep {
                for d in drop {
                    let x = priors.indices.map { s in
                        example.features[k][safe: s] - example.features[d][safe: s]
                    }
                    pairs.append((x, 1 / Double(keep.count * drop.count)))
                }
            }
        }
        guard !pairs.isEmpty else { return }
        // Projected gradient descent on a convex loss; 1/L, the curvature's upper bound, never overshoots.
        let rate = 1 / pairs.reduce(Self.regularization) { $0 + $1.weight * $1.x.reduce(0) { $0 + $1 * $1 } / 4 }
        var w = priors
        for _ in 0..<500 {
            var gradient = zip(w, priors).map { Self.regularization * ($0 - $1) }
            for pair in pairs {
                let margin = zip(w, pair.x).reduce(0) { $0 + $1.0 * $1.1 }
                let surprise = pair.weight / (1 + exp(margin))
                for s in gradient.indices { gradient[s] -= surprise * pair.x[s] }
            }
            let next = zip(w, gradient).map { min(Self.maxWeight, max(0, $0 - rate * $1)) }
            let settled = zip(w, next).allSatisfy { abs($0 - $1) < 1e-7 }
            w = next
            if settled { break }
        }
        weights = w
    }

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
