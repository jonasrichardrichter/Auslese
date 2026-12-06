//
//  AppModelTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import Synchronization
import Testing

@testable import Auslese

@MainActor
struct AppModelTests {
    @Test func filterHidesReviewedGroupsAndShowsCloseCalls() {
        let model = AppModel.preview()
        model.settings.groupFilter = .closeCalls
        #expect(model.visibleGroups.map(\.id) == ["preview-0", "preview-2"])
        model.select("preview-0")
        model.accept()  // done, so hidden: on to the next close call
        #expect(model.selection == "preview-2")

        model.settings.groupFilter = .unreviewed
        #expect(model.visibleGroups.map(\.id) == ["preview-1", "preview-2", "preview-9", "preview-11", "preview-13", "preview-15", "preview-18"])
        model.select("preview-0")
        model.moveGroup(1)  // from a hidden group to its next visible neighbor
        #expect(model.selection == "preview-1")
    }

    @Test func filtersByKindAndFunShotsAndSorts() {
        let model = AppModel.preview()
        model.settings.groupKind = .burst
        #expect(model.visibleGroups.map(\.id) == ["preview-0"] && model.isFiltering)
        (model.settings.groupKind, model.settings.onlyFun) = (nil, true)
        #expect(model.visibleGroups.map(\.id) == ["preview-1"])
        model.settings.keepFun = false  // fun shots aren't marked, so there's nothing to filter by
        #expect(model.visibleGroups.count == PreviewSource.groups.count && !model.isFiltering)
        (model.settings.keepFun, model.settings.onlyFun) = (true, false)

        model.settings.groupSort = .mostPhotos
        #expect(  // a tie keeps newest first
            model.visibleGroups.map(\.id) == [
                "preview-0", "preview-1", "preview-15", "preview-2", "preview-9", "preview-11", "preview-13", "preview-18",
            ])
        model.settings.groupSort = .oldest
        #expect(
            model.visibleGroups.map(\.id) == [
                "preview-18", "preview-15", "preview-13", "preview-11", "preview-9", "preview-2", "preview-1", "preview-0",
            ])
        model.select("preview-0")
        model.accept()
        #expect(model.selection == "preview-18")  // on to the next group in the chosen order
        model.settings.groupFilter = .reviewed
        #expect(model.visibleGroups.map(\.id) == ["preview-0"] && model.selection == "preview-0")
    }

    @Test func bracketsAndMisfiresSuggestWhatFitsThem() throws {
        let model = AppModel.preview()
        let bracket = try #require(model.groups.first { $0.kind == .bracket })
        #expect(bracket.photos.allSatisfy { model.suggestsKeeping($0.id, in: bracket) })
        model.settings.keepBrackets = false
        #expect(bracket.photos.map { model.suggestsKeeping($0.id, in: bracket) } == [true, false, false])
        let misfires = try #require(model.groups.first { $0.kind == .misfire })
        #expect(misfires.photos.allSatisfy { !model.suggestsKeeping($0.id, in: misfires) } && !misfires.isCloseCall)
    }

    @Test func theFunShotIsKeptOnlyWhenWanted() throws {
        let model = AppModel.preview()
        let group = try #require(model.groups.first { $0.id == "preview-1" })
        let fun = RankedPhoto(id: "preview-7", score: 1.1, standing: .weaker, reasons: [], isFun: true)
        let lively = PhotoGroup(id: group.id, kind: group.kind, date: group.date, photos: Array(group.photos.prefix(2)) + [fun])
        #expect(model.suggestsKeeping("preview-7", in: lively) && !model.suggestsKeeping("preview-7", in: group))
        model.settings.keepFun = false
        #expect(!model.suggestsKeeping("preview-7", in: lively) && !model.showsFun(fun))
    }

    @Test func undoAndRedoADoneGroup() {
        let model = AppModel.preview()
        model.select("preview-0")
        #expect(model.undoTitle == nil && model.redoTitle == nil)

        model.accept()
        let staged = model.decisions
        #expect(staged.count == 3 && model.undoTitle?.contains(String(localized: .actionDone)) == true)
        #expect(model.selection != "preview-0")

        model.undo()
        #expect(model.decisions.isEmpty && model.selection == "preview-0")
        #expect(model.undoTitle == nil && model.redoTitle != nil)

        model.redo()
        #expect(model.decisions == staged && model.redoTitle == nil)
    }

    @Test func undoKeepAndDeleteInOpenAndDoneGroups() throws {
        let model = AppModel.preview()
        model.select("preview-1")
        let group = try #require(model.currentGroup)
        model.setKeep(true, photo: "preview-7")  // suggested for deletion
        #expect(model.keeps("preview-7", in: group) && model.undoTitle?.contains(String(localized: .actionKeep)) == true)
        model.undo()
        #expect(!model.keeps("preview-7", in: group))

        // A second model: within one run loop pass UndoManager would group both actions into one undo.
        let done = AppModel.preview(staged: true)
        done.select("preview-0")
        done.setKeep(false, photo: "preview-0")  // the best, in a group already done
        #expect(done.decisions["preview-0"]?.keep == false)
        done.undo()
        #expect(done.decisions["preview-0"]?.keep == true)
    }

    @Test func reviewAlbumCommitsWithoutFreeingSpace() async throws {
        let model = AppModel.preview(staged: true)
        model.settings.removalTarget = .album
        let removal = model.pendingRemoval
        await model.commit()
        #expect(!removal.isEmpty && model.pendingRemoval.isEmpty)
        #expect(removal.allSatisfy { model.decisions[$0] == Decision(keep: false, committed: true) })
        let cleanup = try #require(model.celebration)
        #expect((cleanup.deleted, cleanup.bytes, cleanup.groups, cleanup.kept) == (removal.count, 0, 1, 1))
        #expect(cleanup.toAlbum && cleanup.agreed == 1)  // kept just the best, as suggested
    }

    @Test(.timeLimit(.minutes(1))) func skippedICloudPhotosWaitForTheDownloadSwitch() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)  // left behind: training saves after the test
        let source = CloudSource(count: 12, inCloud: 3)
        var settings = AppSettings()
        (settings.hasCompletedOnboarding, settings.downloadForAnalysis) = (true, false)
        let model = AppModel(source: source, settings: settings, store: try Store(directory: directory))
        await model.start()
        try await settled(model)
        #expect(model.skippedInCloud == 3 && source.downloads == 0)

        let asked = source.requests
        model.refresh()  // what every change in Photos does
        try await settled(model)
        #expect(source.requests == asked && model.skippedInCloud == 3)

        model.settings.downloadForAnalysis = true
        try await settled(model)
        #expect(source.downloads == 3 && model.skippedInCloud == 0)
    }

    @Test(.timeLimit(.minutes(1))) func committingDeletesAndLearnsFromTheGroup() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)  // left behind: training saves after the test
        let (source, store) = (CloudSource(count: 12, inCloud: 0), try Store(directory: directory))
        var settings = AppSettings()
        settings.hasCompletedOnboarding = true
        let model = AppModel(source: source, settings: settings, store: store)
        await model.start()
        try await settled(model)
        let group = try #require(model.groups.first { $0.photos.count > 1 && $0.kind.teaches })
        model.select(group.id)
        model.accept()
        let removal = model.pendingRemoval
        try #require(!removal.isEmpty)

        await model.commit()
        #expect(await source.existing(removal).isEmpty)  // in Recently Deleted
        #expect(await store.examples().map(\.kept) == [group.photos.map { !removal.contains($0.id) }])
        #expect(await store.examples().map(\.corrected) == [false])  // accepted as suggested
        #expect(await store.decisions().count == group.photos.count && model.pendingRemoval.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func aTestRunKeepsEveryPhotoAndRecordsTheChoices() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)  // left behind: training saves after the test
        let (source, store) = (CloudSource(count: 12, inCloud: 0), try Store(directory: directory))
        var settings = AppSettings()
        settings.hasCompletedOnboarding = true
        let model = AppModel(source: source, settings: settings, store: store)
        model.isTestRun = true
        await model.start()
        try await settled(model)
        let group = try #require(model.groups.first { $0.photos.count > 1 && $0.kind.teaches })
        model.select(group.id)
        model.setKeep(false, photo: group.photos[0].id)  // the best goes after all: something to remove, and a correction
        model.accept()
        let removal = model.pendingRemoval
        try #require(!removal.isEmpty)

        await model.commit()
        #expect(await source.existing(removal) == Set(removal))  // nothing left the library
        #expect(model.celebration?.deleted == 0 && model.pendingRemoval.isEmpty)
        let choice = try #require(await store.choices().first)
        #expect(choice.id == group.id && choice.kind == group.kind && choice.photos.map(\.asset.id) == group.photos.map(\.id))
        #expect(choice.photos.map(\.kept) == group.photos.map { !removal.contains($0.id) })
        #expect(choice.photos.map(\.suggested) == group.photos.map { model.suggestsKeeping($0.id, in: group) })
        #expect(choice.photos.indices.filter { choice.photos[$0].suggested != choice.photos[$0].kept } == [0])
        #expect(choice.photos.allSatisfy { !$0.featurePrint.isEmpty })
        // Everything the ranking saw is recorded: ranking it again gives the order shown.
        #expect(Ranker.rank(choice.members, weights: choice.weights).map(\.id) == group.photos.map(\.id))
    }

    /// Waits until the model has read and analyzed the library.
    private func settled(_ model: AppModel) async throws {
        while model.isUpdating { try await Task.sleep(for: .milliseconds(20)) }
    }
}

/// `MockSource` whose last `inCloud` photos are only in iCloud; counts what the app asks for.
nonisolated private final class CloudSource: PhotoSource {
    private let base: MockSource
    private let inCloud: Set<String>
    private let asked = Mutex<[(id: String, network: Bool)]>([])

    init(count: Int, inCloud: Int) {
        base = MockSource(count: count)
        self.inCloud = Set(base.assets.suffix(inCloud).map(\.id))
    }

    var requests: Int { asked.withLock { $0.count } }
    var downloads: Int { asked.withLock { $0.count(where: \.network) } }

    func access() -> PhotoAccess { .authorized }
    func requestAccess() async -> PhotoAccess { .authorized }
    func collections() async -> [PhotoCollection] { await base.collections() }
    func assets(in scope: ScanScope) async -> [PhotoAsset] { await base.assets(in: scope) }
    func image(for id: String, maxPixel: Int, allowNetwork: Bool, progress: (@Sendable (Double) -> Void)?) async -> ImageLoad {
        asked.withLock { $0.append((id, allowNetwork)) }
        if inCloud.contains(id), !allowNetwork { return .inCloud }
        return await base.image(for: id, maxPixel: maxPixel, allowNetwork: allowNetwork, progress: progress)
    }
    func fileSizes(for ids: [String]) async -> [String: Int64] { await base.fileSizes(for: ids) }
    func existing(_ ids: [String]) async -> Set<String> { await base.existing(ids) }
    func remove(_ ids: [String]) async throws { try await base.remove(ids) }
    func collect(_ ids: [String], inAlbum title: String) async throws { try await base.collect(ids, inAlbum: title) }
    func changes() -> AsyncStream<Void> { base.changes() }
}
