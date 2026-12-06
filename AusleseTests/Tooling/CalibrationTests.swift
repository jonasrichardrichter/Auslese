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
                items.append(Grouper.Item(asset: asset, analysis: analysis))
            }
        }
        print("Calibration: \(items.count) of \(assets.count) mock photos analyzed, \(Set(label.values).count) moments")
        Self.misfires(items)
        // As the app does: a blank frame joins nothing.
        items = items.filter { item in !Misfire.isBlank(item.signals.flatMap { Misfire.reason(item.asset, $0, strictness: 0) }) }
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

        Self.distances(items.filter(\.asset.isScreenshot), label: label, window: Grouper.screenshotWindow, name: "screenshots") {
            $0.split(separator: "-")[1] == $1.split(separator: "-")[1]  // of one app
        }
        Self.distances(items.filter { $0.asset.id.hasPrefix("doc-") }, label: label, window: Grouper.documentWindow, name: "pages") { _, _ in true }
        Self.pageTexts(items.filter { $0.asset.id.hasPrefix("doc-") }, label: label)
        Self.kinds(Grouper.cluster(items, mode: .balanced, copies: copies.pairs), source: source, label: label)
    }

    /// How many words shots of one page share, and how many different pages do: `Grouper.documentText` sits between.
    static func pageTexts(_ pages: [Grouper.Item], label: [String: String]) {
        var (same, other) = ([Float](), [Float]())
        for (n, a) in pages.enumerated() {
            for b in pages[(n + 1)...] {
                guard let x = a.signals?.words, let y = b.signals?.words, x.count >= Grouper.documentWords, y.count >= Grouper.documentWords
                else { continue }
                if label[a.asset.id] == label[b.asset.id] { same.append(Grouper.textOverlap(x, y)) } else { other.append(Grouper.textOverlap(x, y)) }
            }
        }
        func describe(_ values: [Float]) -> String {
            let sorted = values.sorted()
            return sorted.isEmpty ? "none" : "\(sorted.count) pairs, \(sorted[0])…\(sorted[sorted.count - 1]) (median \(sorted[sorted.count / 2]))"
        }
        print(
            "Pages read: \(pages.count { $0.signals?.words?.isEmpty == false }) of \(pages.count), "
                + "\(pages.count { $0.signals?.words?.count ?? 0 >= Grouper.documentWords }) with \(Grouper.documentWords) words or more")
        print("Words shared by shots of one page: \(describe(same)); by different pages: \(describe(other))")
    }

    /// Which photos `Misfire` flags: every drawn misfire, and nothing else. Also how sharp and appealing the drawn
    /// photos are, so `Misfire.blurLimit` sits below a shaken shot and above a frame blurred throughout.
    static func misfires(_ items: [Grouper.Item]) {
        func kind(_ id: String) -> String {
            if id.hasPrefix("miss-") { return ["miss (dark)", "miss (white)", "miss (blurred)"][(Int(id.split(separator: "-")[2]) ?? 0) % 3] }
            let prefix = String(id.prefix { $0 != "-" })
            return prefix == "mock" && MockSource.isBlurred(id) ? "mock (shaken)" : prefix
        }
        var found: [String: (flagged: Int, all: Int)] = [:]
        var values: [String: (sharpness: [Float], aesthetics: [Float], brightness: [Float], contrast: [Float])] = [:]
        for item in items {
            guard let signals = item.signals else { continue }
            let k = kind(item.asset.id)
            let flagged = Misfire.reason(item.asset, signals, strictness: 0) != nil
            found[k, default: (0, 0)] = (found[k, default: (0, 0)].flagged + (flagged ? 1 : 0), found[k, default: (0, 0)].all + 1)
            values[k, default: ([], [], [], [])].sharpness.append(signals.sharpness)
            values[k, default: ([], [], [], [])].aesthetics.append(signals.aesthetics)
            values[k, default: ([], [], [], [])].brightness.append(signals.brightness)
            values[k, default: ([], [], [], [])].contrast.append(signals.contrast)
        }
        func range(_ v: [Float]) -> String {
            let sorted = v.sorted()
            return String(format: "%.2f…%.2f (median %.2f)", sorted.first ?? 0, sorted.last ?? 0, sorted.isEmpty ? 0 : sorted[sorted.count / 2])
        }
        for (k, count) in found.sorted(by: { $0.key < $1.key }) {
            let v = values[k]!
            print(
                "Misfires among \(k): \(count.flagged) of \(count.all); sharpness \(range(v.sharpness)), aesthetics \(range(v.aesthetics)), "
                    + "brightness \(range(v.brightness)), contrast \(range(v.contrast))")
        }
        let (documents, others) = (items.filter { $0.asset.id.hasPrefix("doc-") }, items.filter { !$0.asset.id.hasPrefix("doc-") })
        print(
            "Documents: \(documents.count(where: \.isDocument)) of \(documents.count) drawn pages found, \(others.count(where: \.isDocument)) other "
                + "photos taken for one; utility \(documents.count { $0.signals?.isUtility == true }), coverage "
                + "\(range(documents.compactMap { $0.signals?.document })); other photos: utility \(others.count { $0.signals?.isUtility == true }), "
                + "a document found in \(others.count { $0.signals?.document != nil }), coverage \(range(others.compactMap { $0.signals?.document }))"
        )
    }

    /// How far apart shots of one screen (page) are, and how close different screens of one app (pages) come:
    /// `Grouper.screenshotLimit` (`documentLimit`) has to sit between the two.
    static func distances(
        _ screens: [Grouper.Item], label: [String: String], window: TimeInterval, name: String, comparable: (String, String) -> Bool
    ) {
        var (same, other) = ([Float](), [Float]())
        var (sameSoon, otherSoon) = ([Float](), [Float]())  // as close in time as the grouper looks
        for (n, a) in screens.enumerated() {
            for b in screens[(n + 1)...] where comparable(a.asset.id, b.asset.id) {
                let distance = Grouper.distance(a.print, b.print)
                let soon = abs(a.date.timeIntervalSince(b.date)) <= window
                if label[a.asset.id] == label[b.asset.id] {
                    same.append(distance)
                    if soon { sameSoon.append(distance) }
                } else {
                    other.append(distance)
                    if soon { otherSoon.append(distance) }
                }
            }
        }
        for limit: Float in [0.06, 0.08, 0.1, 0.12, 0.14, 0.16] {
            print(
                "Limit for \(name) \(limit): \(sameSoon.count { $0 < limit }) of \(sameSoon.count) pairs of one linked, "
                    + "\(otherSoon.count { $0 < limit }) of \(otherSoon.count) different pairs linked")
        }
        func describe(_ values: [Float]) -> String {
            let sorted = values.sorted()
            guard !sorted.isEmpty else { return "none" }
            return "\(sorted.count) pairs, min \(sorted[0]), median \(sorted[sorted.count / 2]), max \(sorted[sorted.count - 1])"
        }
        print("\(name) of one: \(describe(same)); different ones: \(describe(other))")
    }

    /// Whether groups that are all one moment got the kind they should: screenshots, copies and series.
    static func kinds(_ clusters: [Grouper.Cluster], source: MockSource, label: [String: String]) {
        var counts: [String: (right: Int, all: Int)] = [:]
        for cluster in clusters where Set(cluster.ids.map { label[$0] }).count == 1 {
            let expected: GroupKind?
            if cluster.ids.allSatisfy({ $0.hasPrefix("screen-") }) {
                expected = .screenshot
            } else if cluster.ids.allSatisfy({ $0.hasPrefix("doc-") }) {
                expected = .document
            } else if cluster.ids.allSatisfy({ $0.hasPrefix("bracket-") }) {
                expected = .bracket
            } else if cluster.ids.contains(where: { $0.hasPrefix("copy-") }), Set(cluster.ids.map(MockSource.original)).count == 1 {
                expected = .copy
            } else if let moment = label[cluster.ids[0]], source.series.contains(moment) {
                expected = .burst
            } else {
                expected = nil  // same shot or same moment: the drawing doesn't say which
            }
            guard let expected else { continue }
            let count = counts["\(expected)", default: (0, 0)]
            counts["\(expected)"] = (count.right + (cluster.kind == expected ? 1 : 0), count.all + 1)
        }
        for (kind, count) in counts.sorted(by: { $0.key < $1.key }) { print("Kind \(kind): \(count.right) of \(count.all) right") }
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
