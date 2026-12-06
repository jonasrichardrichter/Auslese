//
//  Store.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import SwiftData

/// Local persistence in SwiftData. Nothing here is ever uploaded.
///
/// Two stores, because they deserve different care:
/// - the analysis cache can always be recomputed, so it lives in Caches (no backups, the system may purge it);
/// - review decisions and what was learned can't, so they live in Application Support.
///
/// Settings are not here: they are `UserDefaults`. Auslese has no secrets, so nothing goes to the Keychain.
@ModelActor
actor Store {
    init(library: URL, cache: URL) throws {
        for url in [library, cache] {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV1.self), migrationPlan: StoreMigrations.self,
            configurations: [
                ModelConfiguration(
                    "Library", schema: Schema([StoredDecision.self, LearnedProfile.self, StoredCleanup.self, StoredExample.self]), url: library),
                ModelConfiguration("Cache", schema: Schema([CachedAnalysis.self]), url: cache),
            ])
        let current = Analyzer.version
        let context = ModelContext(container)
        try? context.delete(model: CachedAnalysis.self, where: #Predicate { $0.analyzerVersion != current })
        try? context.save()
        self.init(modelContainer: container)
    }

    /// Both stores in one folder, for tests.
    init(directory: URL) throws {
        try self.init(library: directory.appending(path: "Library.store"), cache: directory.appending(path: "Cache.store"))
    }

    static func openDefault() throws -> Store {
        try Store(
            library: URL.applicationSupportDirectory.appending(path: "Auslese/Library.store"),
            cache: URL.cachesDirectory.appending(path: "Auslese/Cache.store"))
    }

    // MARK: Analysis cache

    /// Cached analyses of the given photos, or of every photo when `ids` is `nil`.
    func analyses(_ ids: [String]? = nil) -> [String: (version: Double, analysis: PhotoAnalysis)] {
        let decoder = JSONDecoder()
        var result: [String: (Double, PhotoAnalysis)] = [:]
        let descriptors =
            ids?.chunked(500).map { chunk in FetchDescriptor<CachedAnalysis>(predicate: #Predicate { chunk.contains($0.photoID) }) }
            ?? [FetchDescriptor()]
        for row in descriptors.flatMap(fetch) {
            guard let signals = try? decoder.decode(QualitySignals.self, from: row.signals) else { continue }
            let (print, faces) = Self.unpackPrints(row.featurePrint)
            result[row.photoID] = (row.version, PhotoAnalysis(featurePrint: print, facePrints: faces, signals: signals))
        }
        return result
    }

    func save(_ analysis: PhotoAnalysis, id: String, version: Double) {
        guard let signals = try? JSONEncoder().encode(analysis.signals) else { return }
        let prints = Self.packPrints(analysis)
        modelContext.insert(CachedAnalysis(photoID: id, version: version, featurePrint: prints, signals: signals))  // upsert by photoID
        persist()
    }

    /// The scene print and the face prints in one blob of raw `Float`s: their shared length first, then the
    /// scene print, then one print per face. A face print of another length is left out.
    static func packPrints(_ analysis: PhotoAnalysis) -> Data {
        let faces = analysis.facePrints.filter { $0.count == analysis.featurePrint.count }
        let floats = [Float(analysis.featurePrint.count)] + analysis.featurePrint + faces.joined()
        return floats.withUnsafeBytes { Data($0) }
    }

    static func unpackPrints(_ data: Data) -> (scene: [Float], faces: [[Float]]) {
        let floats = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        guard let first = floats.first, first.isFinite, first >= 1, (floats.count - 1) % Int(first) == 0 else { return ([], []) }
        let prints = stride(from: 1, to: floats.count, by: Int(first)).map { Array(floats[$0..<$0 + Int(first)]) }
        return (prints.first ?? [], Array(prints.dropFirst()))
    }

    /// Photo identifiers with a cached analysis.
    func analyzedIDs() -> [String] {
        var descriptor = FetchDescriptor<CachedAnalysis>()
        descriptor.propertiesToFetch = [\.photoID]
        return fetch(descriptor).map(\.photoID)
    }

    /// Drops cached analyses; returns how many were removed.
    @discardableResult
    func removeAnalyses(_ ids: Set<String>) -> Int {
        var removed = 0
        for chunk in Array(ids).chunked(500) {  // keeps the SQL IN list short
            let rows = fetch(FetchDescriptor<CachedAnalysis>(predicate: #Predicate { chunk.contains($0.photoID) }))
            for row in rows { modelContext.delete(row) }
            removed += rows.count
        }
        persist()
        return removed
    }

    // MARK: Decisions

    func decisions() -> [String: Decision] {
        Dictionary(
            fetch(FetchDescriptor<StoredDecision>()).map { ($0.photoID, Decision(keep: $0.keep, committed: $0.committed)) },
            uniquingKeysWith: { _, last in last })
    }

    /// Writes the given decisions; `nil` forgets a photo's decision.
    func setDecisions(_ changes: [String: Decision?]) {
        let forget = changes.filter { $0.value == nil }.map(\.key)
        for chunk in forget.chunked(500) {
            try? modelContext.delete(model: StoredDecision.self, where: #Predicate { chunk.contains($0.photoID) })
        }
        for case (let id, let decision?) in changes {
            modelContext.insert(StoredDecision(photoID: id, keep: decision.keep, committed: decision.committed))
        }
        persist()
    }

    func forgetDecisions() {
        try? modelContext.delete(model: StoredDecision.self)
        persist()
    }

    // MARK: Learned preferences

    func preferences() -> Preferences {
        guard let profile = fetch(FetchDescriptor<LearnedProfile>()).first,
            profile.weights.count <= Signal.allCases.count
        else { return Preferences() }
        // Signals added since the profile was saved start at their prior; what was learned stays.
        let weights = profile.weights + Signal.allCases.dropFirst(profile.weights.count).map(\.prior)
        return Preferences(
            weights: weights, groupingBias: profile.groupingBias, learnedGroups: profile.learnedGroups, misfireStrictness: profile.misfireStrictness)
    }

    func save(_ preferences: Preferences) {
        try? modelContext.delete(model: LearnedProfile.self)
        modelContext.insert(
            LearnedProfile(
                weights: preferences.weights, groupingBias: preferences.groupingBias, learnedGroups: preferences.learnedGroups,
                misfireStrictness: preferences.misfireStrictness))
        persist()
    }

    // MARK: Training examples

    /// The newest finished groups the models learn from; older ones make room.
    static let maxExamples = 2000

    func add(_ examples: [Example]) {
        for example in examples { modelContext.insert(StoredExample(example)) }
        let surplus = ((try? modelContext.fetchCount(FetchDescriptor<StoredExample>())) ?? 0) - Self.maxExamples
        if surplus > 0 {
            var oldest = FetchDescriptor<StoredExample>(sortBy: [SortDescriptor(\.date)])
            oldest.fetchLimit = surplus
            for row in fetch(oldest) { modelContext.delete(row) }
        }
        persist()
    }

    func examples() -> [Example] { fetch(FetchDescriptor<StoredExample>(sortBy: [SortDescriptor(\.date)])).map(\.value) }

    func forgetExamples() {
        try? modelContext.delete(model: StoredExample.self)
        persist()
    }

    // MARK: Statistics

    func record(_ cleanup: Cleanup) {
        modelContext.insert(StoredCleanup(cleanup))
        persist()
    }

    /// Every confirmed cleanup, oldest first.
    func cleanups() -> [Cleanup] {
        fetch(FetchDescriptor<StoredCleanup>(sortBy: [SortDescriptor(\.date)])).map(\.value)
    }

    // MARK: Test runs

    nonisolated var libraryFile: URL? { modelContainer.configurations.first { $0.name == "Library" }?.url }

    /// Groups finished in a test run, one JSON object per line next to the library, for improving the ranking offline.
    nonisolated var choicesFile: URL? { libraryFile?.deletingLastPathComponent().appending(path: "Choices.jsonl") }

    private static let floats = (positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")

    func record(_ choices: [Choice]) {
        guard let file = choicesFile, !choices.isEmpty else { return }
        let encoder = JSONEncoder()
        encoder.nonConformingFloatEncodingStrategy = .convertToString(
            positiveInfinity: Self.floats.positiveInfinity, negativeInfinity: Self.floats.negativeInfinity, nan: Self.floats.nan)
        do {
            let lines = try choices.reduce(into: Data()) { $0 += try encoder.encode($1) + Data("\n".utf8) }
            guard let handle = try? FileHandle(forWritingTo: file) else { return try lines.write(to: file) }
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: lines)
        } catch {
            Log.store.error("Recording \(choices.count) choices failed: \(error)")
        }
    }

    /// Every group recorded in test runs, oldest first.
    func choices() -> [Choice] {
        guard let file = choicesFile, let data = try? Data(contentsOf: file) else { return [] }
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(
            positiveInfinity: Self.floats.positiveInfinity, negativeInfinity: Self.floats.negativeInfinity, nan: Self.floats.nan)
        return data.split(separator: UInt8(ascii: "\n")).compactMap { try? decoder.decode(Choice.self, from: $0) }
    }

    // MARK: Helpers

    private func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) -> [T] {
        do {
            return try modelContext.fetch(descriptor)
        } catch {
            Log.store.error("Fetching \(T.self) failed: \(error)")
            return []
        }
    }

    private func persist() {
        do {
            try modelContext.save()
        } catch {
            Log.store.error("Saving failed: \(error)")
        }
    }
}

// MARK: - Models

/// The models as 1.0 ships them. Once released, V1 never changes: a change that SwiftData can't migrate by
/// itself (rename, new type, converted data) adds `SchemaV2` with copies of the changed models and a stage below.
nonisolated enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [CachedAnalysis.self, StoredDecision.self, LearnedProfile.self, StoredCleanup.self, StoredExample.self]
    }
}

nonisolated enum StoreMigrations: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

/// One photo version's analysis. `analyzerVersion` lets a changed analyzer invalidate everything at once.
@Model
nonisolated final class CachedAnalysis {
    @Attribute(.unique) var photoID: String
    /// The photo's modification date, so edits invalidate the analysis.
    var version: Double
    var analyzerVersion: Int
    /// Scene and face prints (`Store.packPrints`), stored as raw bytes.
    var featurePrint: Data
    /// JSON-encoded `QualitySignals`; a format change just means re-analyzing.
    var signals: Data

    init(photoID: String, version: Double, featurePrint: Data, signals: Data) {
        self.photoID = photoID
        self.version = version
        self.analyzerVersion = Analyzer.version
        self.featurePrint = featurePrint
        self.signals = signals
    }
}

/// Keep or delete for one photo; `committed` once applied in Photos.
@Model
nonisolated final class StoredDecision {
    @Attribute(.unique) var photoID: String
    var keep: Bool
    var committed: Bool
    var decidedAt: Date

    init(photoID: String, keep: Bool, committed: Bool) {
        self.photoID = photoID
        self.keep = keep
        self.committed = committed
        self.decidedAt = .now
    }
}

/// What the ranker learned from finished groups (`Preferences`); a single row.
@Model
nonisolated final class LearnedProfile {
    var weights: [Double]
    var groupingBias: Double
    var learnedGroups: Int
    var misfireStrictness = 0.0

    init(weights: [Double], groupingBias: Double, learnedGroups: Int, misfireStrictness: Double) {
        self.weights = weights
        self.groupingBias = groupingBias
        self.learnedGroups = learnedGroups
        self.misfireStrictness = misfireStrictness
    }
}

/// One confirmed cleanup (`Cleanup`), for statistics; nothing about which photos.
@Model
nonisolated final class StoredCleanup {
    var date: Date
    var deleted: Int
    var bytes: Int64
    var groups: Int
    var kept: Int
    var agreed: Int
    var toAlbum: Bool

    init(_ cleanup: Cleanup) {
        (date, deleted, bytes, groups) = (cleanup.date, cleanup.deleted, cleanup.bytes, cleanup.groups)
        (kept, agreed, toAlbum) = (cleanup.kept, cleanup.agreed, cleanup.toAlbum)
    }

    var value: Cleanup {
        Cleanup(date: date, deleted: deleted, bytes: bytes, groups: groups, kept: kept, agreed: agreed, toAlbum: toAlbum)
    }
}

/// One finished group (`Example`) to learn from: no identifiers, only what the ranking saw and the choice.
@Model
nonisolated final class StoredExample {
    var date: Date
    var kept: [Bool]
    /// `Ranker.features` per photo, one row after another, as raw `Double`s.
    var features: Data
    /// Feature prints per photo, one after another, as raw `Float`s.
    var prints: Data
    var corrected = false

    init(_ example: Example) {
        date = .now
        (kept, corrected) = (example.kept, example.corrected)
        features = Array(example.features.joined()).withUnsafeBufferPointer { Data(buffer: $0) }
        prints = Array(example.prints.joined()).withUnsafeBufferPointer { Data(buffer: $0) }
    }

    var value: Example {
        let features = features.withUnsafeBytes { Array($0.bindMemory(to: Double.self)) }
        let prints = prints.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        let photos = max(kept.count, 1)
        return Example(
            features: features.chunked(max(features.count / photos, 1)), kept: kept, prints: prints.chunked(max(prints.count / photos, 1)),
            corrected: corrected)
    }
}

nonisolated extension Array {
    func chunked(_ size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
