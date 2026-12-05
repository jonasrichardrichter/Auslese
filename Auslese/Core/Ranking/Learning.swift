//
//  Learning.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreML
import CreateMLComponents

/// One finished group as training data: what the ranking saw and what the user kept.
nonisolated struct Example: Sendable, Equatable {
    /// `Ranker.features` per photo, as they were when the user decided (personal style included).
    var features: [[Double]]
    var kept: [Bool]
    /// Scene embeddings (feature prints) per photo, for the personal-style network.
    var prints: [[Float]]

    /// Kept some and deleted some: only such a group says what the user prefers.
    var hasChoice: Bool { kept.contains(true) && kept.contains(false) }
}

nonisolated extension Preferences {
    /// Both models refit to every finished group, off the main actor: the ranking weights and, once
    /// there are enough groups, the personal-style network.
    @concurrent
    func fitted(to examples: [Example], factors: [Double]) async -> (weights: [Double], style: StyleModel?) {
        var fitted = self
        fitted.train(on: examples, factors: factors)
        do {
            return (fitted.weights, try await StyleModel.train(on: examples))
        } catch {
            if !(error is CancellationError) { Log.review.error("Training the personal style failed: \(error)") }
            return (fitted.weights, nil)
        }
    }
}

/// "Personal style": a small neural network on the scene embedding that learns what the photos you
/// keep look like, beyond the named signals. Trained on device with Create ML from finished groups;
/// its opinion becomes one more ranking signal whose weight the linear model learns.
nonisolated struct StyleModel: @unchecked Sendable {  // the fitted model is only read after training
    /// Fewer finished groups don't say enough about taste.
    static let minimumGroups = 20
    private static let keep = "keep"

    private let model: FullyConnectedNetworkClassifierModel<Float, String>
    /// Photos it learned from.
    let photos: Int

    /// `nil` until there are enough finished groups with both a kept and a deleted photo.
    static func train(on examples: [Example]) async throws -> StyleModel? {
        let useful = examples.filter(\.hasChoice)
        let dimension = useful.first?.prints.first?.count ?? 0
        guard useful.count >= minimumGroups, dimension > 0 else { return nil }
        // Every fifth group validates, so training stops before it learns the examples by heart.
        var (training, validation) = ([AnnotatedFeature<MLShapedArray<Float>, String>](), [AnnotatedFeature<MLShapedArray<Float>, String>]())
        for (index, example) in useful.enumerated() {
            for (print, kept) in zip(example.prints, example.kept) where print.count == dimension {
                let sample = AnnotatedFeature(feature: MLShapedArray(scalars: print, shape: [dimension]), annotation: kept ? keep : "delete")
                if index % 5 == 4 { validation.append(sample) } else { training.append(sample) }
            }
        }
        var configuration = FullyConnectedNetworkConfiguration()
        configuration.hiddenUnitCounts = [32]
        configuration.maximumIterations = 60
        configuration.batchSize = 32
        configuration.randomSeed = 7
        let classifier = FullyConnectedNetworkClassifier<Float, String>(labels: [keep, "delete"], configuration: configuration)
        let model = try await classifier.fitted(to: training, validateOn: validation)
        return StyleModel(model: model, photos: training.count + validation.count)
    }

    /// 0…1 per photo: how much it looks like the ones you keep.
    func scores(_ prints: [[Float]]) async throws -> [Float] {
        try await model.applied(to: prints.map { MLShapedArray(scalars: $0, shape: [$0.count]) }).map { $0[Self.keep] ?? 0.5 }
    }
}
