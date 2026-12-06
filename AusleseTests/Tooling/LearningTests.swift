//
//  LearningTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 06.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import Testing

@testable import Auslese

/// Measures whether learning picks up a taste no named signal covers, never on Photos. Run with
/// `scripts/measure.sh learn [count]`.
///
/// `MockSource` draws every shot a little warmer or cooler. A made-up user keeps, in every photo group, the
/// warmest shot that isn't blurred; a noisier one does so two times in three, and one without a taste keeps any
/// sharp shot. The test reviews the groups oldest first and learns after every cleanup of `block` groups, as the
/// app does, once for each way of learning in `learners`. It prints how often the photo ranked first is the one
/// kept, cleanup by cleanup, and how well the style tells shots of one group apart.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["AUSLESE_LEARN"] != nil))
struct LearningTests {
    static let count = Int(ProcessInfo.processInfo.environment["AUSLESE_LEARN"] ?? "") ?? 2000
    /// Groups per cleanup.
    static let block = 10

    /// One way of learning, followed through every cleanup on its own.
    struct Learner {
        let name: String
        var minimumGroups = StyleModel.minimumGroups
        var regularization = StyleModel.regularization
        var marksCorrections = true
        var learns = true

        var preferences = Preferences()
        var style: StyleModel?
        var scores: [String: Float] = [:]
        var examples: [Example] = []
        var hits: [Int] = []

        /// Learns from every finished group, like `Preferences.fitted(to:)` with this learner's settings.
        mutating func retrain(prints: [String: [Float]]) {
            guard learns else { return }
            let groups = examples.count(where: \.hasChoice)
            let dimension = examples.first(where: \.hasChoice)?.prints.first?.count ?? 0
            guard groups >= minimumGroups, dimension > 0 else {
                preferences.weights = Preferences.fit(examples).weights
                return
            }
            let fitted = Preferences.fit(examples, prints: dimension, styleRegularization: regularization)
            preferences.weights = fitted.weights
            style = StyleModel(direction: fitted.style.map(Float.init), groups: groups)
            scores = Dictionary(uniqueKeysWithValues: prints.keys.map { ($0, style!.scores([prints[$0]!])[0]) })
        }
    }

    static let learners = [
        Learner(name: "defaults", learns: false),
        Learner(name: "weights only", minimumGroups: .max),
        Learner(name: "style λ 0.03", regularization: 0.03),
        Learner(name: "style λ 0.1", regularization: 0.1),
        Learner(name: "style λ 0.3", regularization: 0.3),
        Learner(name: "style (as shipped)"),
        Learner(name: "style, corrections count once", marksCorrections: false),
    ]

    /// Made-up users: how often each keeps the warmest sharp shot rather than any sharp one (`keep`).
    static let users: [(name: String, taste: Double)] = [("warm taste", 1), ("warm taste, 1 in 3 at random", 2.0 / 3), ("no taste", 0)]

    @Test func learnsAHiddenTaste() async throws {
        let source = MockSource(count: Self.count)
        let assets = Dictionary(uniqueKeysWithValues: source.assets.map { ($0.id, $0) })
        let analyses = try await Self.analyze(source)
        let items = analyses.compactMap { id, analysis in
            assets[id].map { Grouper.Item(asset: $0, print: analysis.featurePrint, faces: analysis.signals.faceCount, people: analysis.facePrints) }
        }
        var copies = Grouper.Copies()
        copies.update(with: items)
        let groups = Grouper.cluster(items, mode: .balanced, copies: copies.pairs)
            .filter { $0.kind.teaches && $0.ids.count > 1 }
            .sorted { (assets[$0.ids[0]]?.creationDate ?? .distantPast) < (assets[$1.ids[0]]?.creationDate ?? .distantPast) }
        let prints = Dictionary(uniqueKeysWithValues: groups.flatMap(\.ids).compactMap { id in analyses[id].map { (id, $0.featurePrint) } })
        print("Learning: \(analyses.count) photos analyzed, \(groups.count) photo groups, \(Self.block) per cleanup")
        for user in Self.users {
            print("— \(user.name) —")
            Self.review(groups, assets: assets, analyses: analyses, prints: prints, taste: user.taste)
        }
    }

    static func review(
        _ groups: [Grouper.Cluster], assets: [String: PhotoAsset], analyses: [String: PhotoAnalysis], prints: [String: [Float]],
        taste: Double
    ) {
        var learners = Self.learners
        for start in stride(from: 0, to: groups.count, by: Self.block) {
            for n in learners.indices {
                var hits = 0
                for group in groups[start..<min(start + Self.block, groups.count)] {
                    let keep = keep(group.ids, taste: taste)
                    let members = group.ids.compactMap {
                        Grouper.member($0, assets: assets, analyses: analyses, styleScores: learners[n].scores)
                    }
                    let first = Ranker.rank(members, weights: learners[n].preferences.weights)[0].id == keep
                    hits += first ? 1 : 0
                    let kept = members.map { $0.asset.id == keep }
                    learners[n].preferences.learn(kept: kept)
                    learners[n].examples.append(
                        Example(
                            features: Ranker.features(members), kept: kept, prints: members.compactMap { prints[$0.asset.id] },
                            corrected: learners[n].marksCorrections && !first))
                }
                learners[n].hits.append(hits)
                learners[n].retrain(prints: prints)
            }
        }

        var rows = ["groups," + learners.map(\.name).joined(separator: ",")]
        for (b, start) in stride(from: 0, to: groups.count, by: Self.block).enumerated() {
            rows.append("\(min(start + Self.block, groups.count)),\(learners.map { "\($0.hits[b])" }.joined(separator: ","))")
        }
        let csv = rows.joined(separator: "\n")
        print(csv)
        Attachment.record(Data(csv.utf8), named: "learning.csv")
        let half = learners[0].hits.count / 2
        for learner in learners {
            let all = learner.hits.reduce(0, +)
            let late = learner.hits.dropFirst(half).reduce(0, +)
            let lateGroups = groups.count - half * Self.block
            print(
                String(
                    format: "%@: %.1f %% of all groups, %.1f %% of the second half%@", learner.name, 100 * Double(all) / Double(groups.count),
                    100 * Double(late) / Double(lateGroups), Self.spread(groups.map(\.ids), scores: learner.scores)))
        }
    }

    /// A shot that isn't blurred: with chance `taste` the warmest, otherwise any, the same each run.
    static func keep(_ ids: [String], taste: Double) -> String {
        let sharp = ids.filter { !MockSource.isBlurred($0) }
        let candidates = sharp.isEmpty ? ids : sharp
        var random = SplitMix(seed: ids[0].utf8.reduce(7) { $0 &* 31 &+ UInt64($1) })
        guard Double.random(in: 0..<1, using: &random) < taste else { return candidates.randomElement(using: &random)! }
        return candidates.max { MockSource.warmth(of: $0) < MockSource.warmth(of: $1) }!
    }

    /// Whether style scores tell shots of one group apart (they have to) or mostly tell groups apart, and how
    /// often they order two shots of one group the way the hidden taste does.
    static func spread(_ groups: [[String]], scores: [String: Float]) -> String {
        guard !scores.isEmpty else { return "" }
        func deviation(_ values: [Double]) -> Double {
            let mean = values.reduce(0, +) / Double(values.count)
            return (values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)).squareRoot()
        }
        let values = groups.map { $0.compactMap { scores[$0].map(Double.init) } }.filter { $0.count > 1 }
        let within = values.map(deviation).reduce(0, +) / Double(values.count)
        let across = deviation(values.map { $0.reduce(0, +) / Double($0.count) })
        var (agree, pairs) = (0, 0)
        for ids in groups {
            for (n, a) in ids.enumerated() {
                for b in ids[(n + 1)...] {
                    guard let sa = scores[a], let sb = scores[b] else { continue }
                    pairs += 1
                    if (sa > sb) == (MockSource.warmth(of: a) > MockSource.warmth(of: b)) { agree += 1 }
                }
            }
        }
        return String(
            format: "; style spread within groups %.3f, across %.3f; orders %.1f %% of pairs like the taste", within, across,
            100 * Double(agree) / Double(max(pairs, 1)))
    }

    static func analyze(_ source: MockSource) async throws -> [String: PhotoAnalysis] {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try Store(directory: directory)
        var analyses: [String: PhotoAnalysis] = [:]
        for await event in Pipeline.run(source.assets, source: source, store: store, allowNetwork: true) {
            if case .analyzed(let id, let analysis) = event { analyses[id] = analysis }
        }
        return analyses
    }
}
