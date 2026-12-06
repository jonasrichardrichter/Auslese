//
//  CalibrationTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import Testing

@testable import Auslese

/// Scores grouping against `MockSource`'s known moments, never Photos. Run with `scripts/measure.sh calibrate [count]`.
///
/// The test analyzes the mock photos like a scan does, groups them with every mode and a range of
/// thresholds, and prints pairwise precision, recall and F1 against the moments they were drawn from.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["AUSLESE_CALIBRATE"] != nil))
struct CalibrationTests {
    static let count = Int(ProcessInfo.processInfo.environment["AUSLESE_CALIBRATE"] ?? "") ?? 1000

    @Test func groupingAgainstKnownMoments() async throws {
        let source = MockSource(count: Self.count)
        let assets = Dictionary(uniqueKeysWithValues: source.assets.map { ($0.id, $0) })
        let label = assets.mapValues { MockSource.moment(of: $0.id) }

        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try Store(directory: directory)
        var items: [Grouper.Item] = []
        for await event in Pipeline.run(source.assets, source: source, store: store, allowNetwork: true) {
            if case .analyzed(let id, let analysis) = event, let asset = assets[id] {
                items.append(Grouper.Item(asset: asset, print: analysis.featurePrint, faces: analysis.signals.faceCount, people: analysis.facePrints))
            }
        }
        print("Calibration: \(items.count) of \(assets.count) mock photos analyzed, \(Set(label.values).count) moments")
        var copies = Grouper.Copies()
        copies.update(with: items)
        print("Copies across time: \(copies.pairs.count) pairs, \(copies.pairs.count { label[$0.first] != label[$0.second] }) across moments")

        var rows = ["mode,bias,threshold,precision,recall,f1"]
        for mode in GroupingMode.allCases {
            var best: (bias: Float, score: PairScore)?
            for step in -4...4 {
                let bias = Float(step) * 0.05
                let score = PairScore(truth: label, predicted: Grouper.cluster(items, mode: mode, bias: bias, copies: copies.pairs).map(\.ids))
                rows.append("\(mode),\(bias),\(Grouper.parameters(mode).threshold + bias),\(score.precision),\(score.recall),\(score.f1)")
                if score.f1 > best?.score.f1 ?? -1 { best = (bias, score) }
            }
            if let best {
                print("\(mode): best bias \(best.bias) → precision \(best.score.precision), recall \(best.score.recall), F1 \(best.score.f1)")
            }
        }
        let csv = rows.joined(separator: "\n")
        print(csv)
        Attachment.record(Data(csv.utf8), named: "calibration.csv")
    }
}

/// Pairwise agreement of a clustering with labeled groups: a pair counts when both put the two photos together.
struct PairScore {
    var truePairs = 0, falsePairs = 0, missedPairs = 0

    /// `truth` labels every photo; `predicted` lists groups of two or more (everything else stands alone).
    init(truth: [String: String], predicted: [[String]]) {
        var cluster: [String: Int] = [:]
        for (index, ids) in predicted.enumerated() { for id in ids { cluster[id] = index } }
        let ids = truth.keys.sorted()
        for (i, a) in ids.enumerated() {
            for b in ids[(i + 1)...] {
                let together = cluster[a] != nil && cluster[a] == cluster[b]
                let belong = truth[a] == truth[b]
                if together, belong { truePairs += 1 } else if together { falsePairs += 1 } else if belong { missedPairs += 1 }
            }
        }
    }

    var precision: Double { truePairs + falsePairs == 0 ? 1 : Double(truePairs) / Double(truePairs + falsePairs) }
    var recall: Double { truePairs + missedPairs == 0 ? 1 : Double(truePairs) / Double(truePairs + missedPairs) }
    var f1: Double { precision + recall == 0 ? 0 : 2 * precision * recall / (precision + recall) }
}

struct PairScoreTests {
    @Test func countsPairsTogetherAndApart() {
        let truth = ["a": "x", "b": "x", "c": "x", "d": "d", "e": "e"]
        let score = PairScore(truth: truth, predicted: [["a", "b"], ["d", "e"]])
        #expect(score.truePairs == 1)  // a–b
        #expect(score.missedPairs == 2)  // a–c, b–c
        #expect(score.falsePairs == 1)  // d–e
        #expect(abs(score.f1 - 0.4) < 0.0001)
    }
}
