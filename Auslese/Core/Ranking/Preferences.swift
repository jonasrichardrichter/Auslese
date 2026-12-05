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

    static let learningRate = 0.5
    static let pullToPrior = 0.02
    static let maxBias = 0.08

    /// Pairwise logistic (Bradley–Terry) update: every kept photo should outscore every deleted one.
    /// `factors` are the user's priorities the ranking multiplied the weights with (1 = normal).
    mutating func learn(features: [[Double]], kept: [Bool], factors: [Double]? = nil) {
        let factors = factors ?? Array(repeating: 1, count: weights.count)
        let keep = features.indices.filter { kept[$0] }
        let drop = features.indices.filter { !kept[$0] }
        guard !keep.isEmpty else { return }  // deleting a whole group says nothing about ranking
        learnedGroups += 1
        guard !drop.isEmpty else {
            groupingBias = max(-Self.maxBias, groupingBias - 0.01)  // kept everything: group less eagerly
            return
        }
        groupingBias = min(Self.maxBias, groupingBias + 0.005)

        let rate = Self.learningRate / Double(keep.count * drop.count)
        var step = Array(repeating: 0.0, count: weights.count)
        for k in keep {
            for d in drop {
                let x = zip(zip(features[k], features[d]), factors).map { ($0.0 - $0.1) * $1 }
                let margin = zip(weights, x).reduce(0) { $0 + $1.0 * $1.1 }
                let surprise = 1 - 1 / (1 + exp(-margin))
                for s in step.indices { step[s] += rate * surprise * x[s] }
            }
        }
        for s in weights.indices {
            let prior = Signal.allCases[s].prior
            let updated = weights[s] + step[s]
            weights[s] = min(4, max(0, updated + Self.pullToPrior * (prior - updated)))
        }
    }

    enum Emphasis: String {
        case more = "Matters more to you"
        case usual = "As expected"
        case less = "Matters less to you"
    }

    func emphasis(_ signal: Signal) -> Emphasis {
        let ratio = weights[signal.rawValue] / signal.prior
        return ratio > 1.25 ? .more : ratio < 0.8 ? .less : .usual
    }
}
