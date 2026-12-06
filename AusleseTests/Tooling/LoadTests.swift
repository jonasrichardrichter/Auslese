//
//  LoadTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Darwin
import Foundation
import Testing

@testable import Auslese

/// Times grouping, ranking and the store on a synthetic library, 50 000 photos by default.
/// Run optimized with `scripts/measure.sh load [count]`; real scan time comes from `scripts/profile.sh scan`.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["AUSLESE_LOAD"] != nil), .serialized)
struct LoadTests {
    static let count = Int(ProcessInfo.processInfo.environment["AUSLESE_LOAD"] ?? "") ?? 50_000
    /// Vision's feature print length (revision 2).
    static let dimensions = 768

    @Test func groupingAndRanking() {
        let (items, analyses) = measure("Build \(Self.count) synthetic photos") { Self.library() }
        let printBytes = Self.count * Self.dimensions * MemoryLayout<Float>.size
        print("Feature prints alone: \(Int64(printBytes).formatted(.byteCount(style: .memory)))")

        var copies = Grouper.Copies()
        measure("Search copies, all \(Self.count) photos new (first grouping after launch)") { copies.update(with: items) }
        var later = Grouper.Copies()
        later.update(with: Array(items.dropLast(100)))
        measure("Search copies, 100 photos new (while scanning)") { later.update(with: items) }
        print("Pairs of copies: \(copies.pairs.count)")

        for mode in GroupingMode.allCases {
            let clusters = measure("Group (\(mode))") { Grouper.cluster(items, mode: mode, copies: copies.pairs) }
            let weights = Preferences().weights
            let ranked = measure("Rank \(clusters.count) groups") {
                clusters.map { cluster in
                    Ranker.rank(cluster.ids.map { (asset: items[Int($0)!].asset, signals: analyses[Int($0)!].signals) }, weights: weights)
                }
            }
            #expect(ranked.count == clusters.count)
        }
    }

    @Test func storeSavesAndLoads() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try Store(directory: directory)
        let (items, analyses) = Self.library()

        let started = ContinuousClock.now
        for (item, analysis) in zip(items, analyses) { await store.save(analysis, id: item.asset.id, version: 0) }
        report("Save \(Self.count) analyses one by one (as a scan does)", ContinuousClock.now - started)

        let loaded = await measureAsync("Load all analyses (each launch)") { await store.analyses() }
        #expect(loaded.count == Self.count)
        _ = await measureAsync("Read analyzed IDs (prune)") { await store.analyzedIDs() }
        let size = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])
            .reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        print("Store on disk: \(Int64(size).formatted(.byteCount(style: .file)))")
    }

    // MARK: Synthetic library

    /// Sessions a few hours apart; within one, bursts of 1–8 shots seconds apart, mostly of one scene.
    static func library() -> ([Grouper.Item], [PhotoAnalysis]) {
        var random = SplitMix(seed: 42)
        var items: [Grouper.Item] = []
        var analyses: [PhotoAnalysis] = []
        items.reserveCapacity(count)
        analyses.reserveCapacity(count)
        var time: TimeInterval = 0
        var scene = unitVector(&random)
        while items.count < count {
            time += Double.random(in: 600...14_400, using: &random)
            if Double.random(in: 0..<1, using: &random) < 0.7 { scene = unitVector(&random) }
            for _ in 0..<min(Int.random(in: 1...8, using: &random), count - items.count) {
                time += Double.random(in: 1...20, using: &random)
                let print = normalized(zip(scene, unitVector(&random)).map { $0 + 0.18 * $1 })
                let faces = Int.random(in: 0...2, using: &random)
                let signals = QualitySignals(
                    sharpness: .random(in: 2...8, using: &random), exposure: .random(in: 0.4...1, using: &random),
                    aesthetics: .random(in: -0.5...0.5, using: &random), lensClean: 1, faceCount: faces,
                    faceQuality: faces > 0 ? .random(in: 0...1, using: &random) : nil,
                    faceSharpness: faces > 0 ? .random(in: 2...8, using: &random) : nil,
                    eyesOpen: faces > 0 ? .random(in: 0...0.4, using: &random) : nil,
                    othersEyesOpen: faces > 1 ? .random(in: 0...0.4, using: &random) : nil,
                    othersFaceQuality: faces > 1 ? .random(in: 0...1, using: &random) : nil,
                    contrast: .random(in: 0.1...0.3, using: &random), colorfulness: .random(in: 0...0.4, using: &random),
                    horizonTilt: nil, framing: .random(in: 0...1, using: &random))
                let asset = PhotoAsset(
                    id: String(items.count), creationDate: Date(timeIntervalSinceReferenceDate: time), modificationDate: nil,
                    pixelWidth: 4032, pixelHeight: 3024, burstID: nil, isFavorite: false)
                items.append(Grouper.Item(asset: asset, print: print, faces: faces))
                analyses.append(PhotoAnalysis(featurePrint: print, signals: signals))
            }
        }
        return (items, analyses)
    }

    static func unitVector(_ random: inout SplitMix) -> [Float] {
        normalized((0..<dimensions).map { _ in Float.random(in: -1...1, using: &random) })
    }

    static func normalized(_ v: [Float]) -> [Float] {
        let length = v.reduce(0) { $0 + $1 * $1 }.squareRoot()
        return v.map { $0 / length }
    }
}

/// Scans `MockSource` like the app does: Vision analyzes every drawn photo, the store saves it, then
/// grouping and ranking run on the real feature prints. Run optimized with `scripts/measure.sh scan [count]`.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["AUSLESE_SCAN"] != nil))
struct ScanTests {
    static let count = Int(ProcessInfo.processInfo.environment["AUSLESE_SCAN"] ?? "") ?? 50_000

    @Test func scanMockLibrary() async throws {
        let source = MockSource(count: Self.count)
        let drawing = ContinuousClock.now
        for asset in source.assets.prefix(100) { _ = MockSource.draw(id: asset.id, width: 1024, height: 768) }
        print("Drawing a mock photo (not part of a real scan): \((ContinuousClock.now - drawing) / 100)")

        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try Store(directory: directory)
        let assets = Dictionary(uniqueKeysWithValues: source.assets.map { ($0.id, $0) })
        var items: [Grouper.Item] = []
        var analyses: [String: PhotoAnalysis] = [:]
        let started = ContinuousClock.now
        for await event in Pipeline.run(source.assets, source: source, store: store, allowNetwork: false) {
            guard case .analyzed(let id, let analysis) = event, let asset = assets[id] else { continue }
            items.append(Grouper.Item(asset: asset, print: analysis.featurePrint, faces: analysis.signals.faceCount, people: analysis.facePrints))
            analyses[id] = analysis
            if items.count.isMultiple(of: 5000) { report("Analyzed \(items.count)", ContinuousClock.now - started) }
        }
        let elapsed = ContinuousClock.now - started
        report("Scan \(items.count) of \(Self.count) photos, \(elapsed / max(items.count, 1)) each", elapsed)
        #expect(items.count == Self.count)

        for mode in GroupingMode.allCases {
            let clusters = measure("Group (\(mode))") { Grouper.cluster(items, mode: mode) }
            let weights = Preferences().weights
            _ = measure("Rank \(clusters.count) groups") {
                clusters.map { cluster in
                    Ranker.rank(cluster.ids.map { (asset: assets[$0]!, signals: analyses[$0]!.signals) }, weights: weights)
                }
            }
        }
        _ = await measureAsync("Load all analyses (each launch)") { await store.analyses() }
    }
}

private func measure<T>(_ label: String, _ work: () -> T) -> T {
    let started = ContinuousClock.now
    let result = work()
    report(label, ContinuousClock.now - started)
    return result
}

private func measureAsync<T>(_ label: String, _ work: () async -> T) async -> T {
    let started = ContinuousClock.now
    let result = await work()
    report(label, ContinuousClock.now - started)
    return result
}

/// Time, plus the process's peak resident memory so far.
private func report(_ label: String, _ duration: Duration) {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    let peak = Int64(usage.ru_maxrss).formatted(.byteCount(style: .memory))  // bytes on macOS
    print("\(label): \(duration.formatted(.units(allowed: [.seconds, .milliseconds], fractionalPart: .show(length: 0)))), peak memory \(peak)")
}
