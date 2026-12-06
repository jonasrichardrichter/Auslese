//
//  StoreTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import SwiftData
import Testing

@testable import Auslese

struct StoreTests {
    @Test func roundTripsAnalysesDecisionsAndPreferences() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try Store(directory: directory)
        let analysis = PhotoAnalysis(
            featurePrint: featurePrint(2), facePrints: [featurePrint(5), featurePrint(6)], signals: signals(faceSharpness: 3, eyes: 0.2, faces: 2))
        await store.save(analysis, id: "x", version: 42)
        await store.setDecisions(["x": Decision(keep: false, committed: false), "y": Decision(keep: true, committed: true)])
        await store.setDecisions(["y": nil])
        var preferences = Preferences()
        preferences.groupingBias = 0.03
        await store.save(preferences)

        let reopened = try Store(directory: directory)
        let cached = await reopened.analyses()["x"]
        #expect(cached?.version == 42)
        #expect(cached?.analysis.featurePrint == featurePrint(2))
        #expect(cached?.analysis.facePrints == [featurePrint(5), featurePrint(6)])
        #expect(cached?.analysis.signals.eyesOpen == 0.2)
        #expect(await reopened.decisions() == ["x": Decision(keep: false, committed: false)])
        #expect(await reopened.preferences() == preferences)
    }

    /// A library written before newer models existed opens with its decisions intact.
    @Test func opensALibraryFromBeforeNewModels() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let library = directory.appending(path: "Library.store")
        do {
            let schema = Schema([StoredDecision.self, LearnedProfile.self])
            let old = try ModelContainer(for: schema, configurations: ModelConfiguration("Library", schema: schema, url: library))
            let context = ModelContext(old)
            context.insert(StoredDecision(photoID: "x", keep: true, committed: true))
            try context.save()
        }
        let store = try Store(library: library, cache: directory.appending(path: "Cache.store"))
        #expect(await store.decisions() == ["x": Decision(keep: true, committed: true)])
        #expect(await store.cleanups().isEmpty)
    }

    /// Libraries from before the schema was versioned open as V1.
    @Test func opensALibraryFromBeforeVersioning() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let (library, cache) = (directory.appending(path: "Library.store"), directory.appending(path: "Cache.store"))
        do {
            let old = try ModelContainer(
                for: Schema(SchemaV1.models),
                configurations: [
                    ModelConfiguration(
                        "Library", schema: Schema([StoredDecision.self, LearnedProfile.self, StoredCleanup.self, StoredExample.self]), url: library),
                    ModelConfiguration("Cache", schema: Schema([CachedAnalysis.self]), url: cache),
                ])
            let context = ModelContext(old)
            context.insert(StoredDecision(photoID: "x", keep: false, committed: true))
            try context.save()
        }
        let store = try Store(library: library, cache: cache)
        #expect(await store.decisions() == ["x": Decision(keep: false, committed: true)])
    }

    @Test func newSignalsStartAtTheirPriorAndLearnedWeightsStay() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try Store(directory: directory)
        var preferences = Preferences()
        preferences.weights = Array(repeating: 3, count: 9)  // saved when there were nine signals
        preferences.learnedGroups = 12
        await store.save(preferences)
        let loaded = await store.preferences()
        #expect(loaded.weights.count == Signal.allCases.count && loaded.learnedGroups == 12)
        #expect(loaded.weights.prefix(9).allSatisfy { $0 == 3 })
        #expect(loaded.weights.last == Signal.allCases.last?.prior)
    }

    @Test func keepsTrainingExamplesUntilLearningIsReset() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try Store(directory: directory)
        let example = Example(features: [[1, 0.5], [0, 0.25]], kept: [true, false], prints: [featurePrint(1), featurePrint(2)])
        await store.add([example])

        #expect(try await Store(directory: directory).examples() == [example])
        await store.forgetExamples()
        #expect(await store.examples().isEmpty)
    }

    @Test func keepsCleanupsInOrder() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let later = Cleanup(date: .now, deleted: 3, bytes: 9_000_000, groups: 2, kept: 2, agreed: 1)
        let earlier = Cleanup(date: .now - 3600, deleted: 1, bytes: 0, groups: 1, kept: 1, toAlbum: true)
        let store = try Store(directory: directory)
        await store.record(later)
        await store.record(earlier)
        #expect(await (try Store(directory: directory)).cleanups() == [earlier, later])
    }

    @Test func savingAgainReplacesAndPruningRemovesOnlyTheGivenPhotos() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try Store(directory: directory)
        let analysis = PhotoAnalysis(featurePrint: featurePrint(1), signals: signals())
        await store.save(analysis, id: "a", version: 1)
        await store.save(analysis, id: "a", version: 2)  // edited photo
        await store.save(analysis, id: "b", version: 1)
        await store.save(analysis, id: "c", version: 1)
        #expect(await store.analyses()["a"]?.version == 2)
        #expect(await Set(store.analyzedIDs()) == ["a", "b", "c"])

        #expect(await store.removeAnalyses(["b", "gone"]) == 1)
        #expect(await Set(store.analyses().keys) == ["a", "c"])
        #expect(await Set(store.analyses(["c", "gone"]).keys) == ["c"])  // a library change reads only its photos
    }

    @Test func keepsOnlyTheNewestTrainingExamples() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try Store(directory: directory)
        let old = Example(features: [[1], [0]], kept: [true, false], prints: [featurePrint(1), featurePrint(2)])
        let new = Example(features: [[0], [1]], kept: [false, true], prints: [featurePrint(2), featurePrint(1)])
        await store.add(Array(repeating: old, count: Store.maxExamples))
        await store.add([new, new])
        let examples = await store.examples()
        #expect(examples.count == Store.maxExamples)
        #expect(examples.suffix(2) == [new, new] && examples.first == old)
    }
}
