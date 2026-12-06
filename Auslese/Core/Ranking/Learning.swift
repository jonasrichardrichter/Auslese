//
//  Learning.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Accelerate
import Foundation

nonisolated struct Example: Sendable, Equatable {
    /// `Ranker.features` per photo, as they were when the user decided.
    var features: [[Double]]
    var kept: [Bool]
    /// Scene embeddings (feature prints) per photo, for the personal style.
    var prints: [[Float]]
    /// The user changed what Auslese suggested keeping: such a group says more than one accepted as it was.
    var corrected = false

    /// Kept some and deleted some: only such a group says what the user prefers.
    var hasChoice: Bool { kept.contains(true) && kept.contains(false) }
    /// How much the group's pairs count in all: a correction twice as much.
    var weight: Double { corrected ? 2 : 1 }
}

nonisolated extension Preferences {
    /// Refits the weights and, once enough groups are finished, the personal style to every finished group,
    /// off the main actor.
    @concurrent
    func fitted(to examples: [Example]) async -> (weights: [Double], style: StyleModel?) {
        let groups = examples.count(where: \.hasChoice)
        let dimension = examples.first(where: \.hasChoice)?.prints.first?.count ?? 0
        guard groups >= StyleModel.minimumGroups, dimension > 0 else { return (Self.fit(examples).weights, nil) }
        let (weights, direction) = Self.fit(examples, prints: dimension)
        return (weights, StyleModel(direction: direction.map(Float.init), groups: groups))
    }

    /// Pairwise logistic (Bradley–Terry) regression over every finished group: each kept photo should outscore
    /// each deleted one. The named signals' weights stay near their priors, about two groups' worth, and within
    /// 0…`maxWeight`. With `prints`, a direction in scene-embedding space learns what the named signals miss,
    /// pulled toward nothing: the personal style. A fact of the whole scene cancels out in a difference, so the
    /// direction carries over to scenes never reviewed. Each group counts once however many pairs it has.
    static func fit(_ examples: [Example], prints dimension: Int = 0, styleRegularization: Double = StyleModel.regularization)
        -> (weights: [Double], style: [Double])
    {
        let priors = Signal.allCases.map(\.prior)
        var pairs: [Pairwise.Pair] = []
        for example in examples where example.features.count == example.kept.count {
            let keep = example.kept.indices.filter { example.kept[$0] }
            let drop = example.kept.indices.filter { !example.kept[$0] }
            let prints = example.prints.count == example.kept.count && example.prints.allSatisfy { $0.count == dimension }
            for k in keep {
                for d in drop {
                    var x = Signal.allCases.map { signal in
                        // Weights that don't learn stay put; the style's is learned by the direction below.
                        signal.isLearned ? example.features[k][safe: signal.rawValue] - example.features[d][safe: signal.rawValue] : 0
                    }
                    x += (0..<dimension).map { prints ? Double(example.prints[k][$0] - example.prints[d][$0]) : 0 }
                    pairs.append(Pairwise.Pair(x: x, weight: example.weight / Double(keep.count * drop.count)))
                }
            }
        }
        let fitted = Pairwise.fit(
            pairs, prior: priors + Array(repeating: 0, count: dimension),
            regularization: Array(repeating: regularization, count: priors.count) + Array(repeating: styleRegularization, count: dimension),
            bounds: Array(repeating: 0...maxWeight, count: priors.count) + Array(repeating: -.infinity ... .infinity, count: dimension))
        return (Array(fitted.prefix(priors.count)), Array(fitted.dropFirst(priors.count)))
    }
}

/// How many finished photo groups kept exactly what Auslese suggested: rising, it shows the learning working.
nonisolated struct Agreement: Sendable, Equatable {
    var agreed = 0, groups = 0

    /// The newest `window` groups, and the `window` before them.
    static func recent(_ examples: [Example], window: Int = 50) -> (latest: Agreement, before: Agreement) {
        func count(_ slice: ArraySlice<Example>) -> Agreement { Agreement(agreed: slice.count { !$0.corrected }, groups: slice.count) }
        return (count(examples.suffix(window)), count(examples.dropLast(window).suffix(window)))
    }
}

/// The personal style: a direction in scene-embedding space from the photos you delete toward the ones you
/// keep, among shots of the same scene.
nonisolated struct StyleModel: Sendable, Equatable {
    /// Fewer finished groups don't say enough about taste. Measured with `scripts/measure.sh learn`: starting
    /// after 4, 8 or 20 groups ranked the same, as the pull toward nothing keeps an early direction weak.
    static let minimumGroups = 8
    /// How strongly the direction stays near nothing. Measured with `scripts/measure.sh learn` on 252 mock groups
    /// and a made-up user with a hidden taste: at 0.3 the photo ranked first is the one kept in 69 % of the later
    /// groups (57 % if a third of the choices are random), against 57 % with the Create ML classifier this replaced
    /// and 35 % with the weights alone. Weaker pulls gained little; for a user without a taste none cost much.
    static let regularization = 0.3

    let direction: [Float]
    /// Finished groups with a kept and a deleted photo it learned from.
    let groups: Int

    /// Log-odds per photo: only differences within a group mean anything, 1 is about a 3:1 preference.
    func scores(_ prints: [[Float]]) -> [Float] {
        prints.map { $0.count == direction.count ? vDSP.dot($0, direction) : 0 }
    }
}

/// Pairwise logistic regression with a pull toward a prior and box bounds per coordinate.
nonisolated enum Pairwise {
    /// `x` is the kept photo's features minus the deleted one's.
    struct Pair {
        var x: [Double]
        var weight: Double
    }

    /// Finds `w` so that `w · x > 0` for each pair, at least loss plus each coordinate's
    /// `regularization / 2 · (w − prior)²`, inside `bounds`.
    static func fit(_ pairs: [Pair], prior: [Double], regularization: [Double], bounds: [ClosedRange<Double>]) -> [Double] {
        guard !pairs.isEmpty, let strongest = regularization.max(), let weakest = regularization.min() else { return prior }
        // Accelerated projected gradient descent on a strongly convex loss: a step of 1/L, the curvature's upper
        // bound, never overshoots, and momentum set by the weakest pull settles hundreds of dimensions quickly.
        let curvature = strongest + pairs.reduce(0) { $0 + $1.weight * vDSP.sumOfSquares($1.x) / 4 }
        let momentum = (curvature.squareRoot() - weakest.squareRoot()) / (curvature.squareRoot() + weakest.squareRoot())
        var (w, y) = (prior, prior)
        for _ in 0..<1000 {
            var gradient = vDSP.multiply(regularization, vDSP.subtract(y, prior))
            for pair in pairs {
                let surprise = pair.weight / (1 + exp(vDSP.dot(y, pair.x)))
                vDSP.add(multiplication: (pair.x, -surprise), gradient, result: &gradient)
            }
            let next = y.indices.map { min(bounds[$0].upperBound, max(bounds[$0].lowerBound, y[$0] - gradient[$0] / curvature)) }
            let settled = zip(w, next).allSatisfy { abs($0 - $1) < 1e-7 }
            y = zip(next, w).map { $0 + momentum * ($0 - $1) }
            w = next
            if settled { break }
        }
        return w
    }
}
