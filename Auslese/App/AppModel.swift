//
//  AppModel.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import OSLog
import Photos
import SwiftUI

/// App state and flow: scan → group → review → confirm. Owns decisions and undo.
@Observable
final class AppModel {
    enum Screen { case onboarding, access, review }
    enum Layout { case grid, compare }
    /// Which photos start out as "keep" before the user decides.
    enum KeepSuggestion: String, CaseIterable, Identifiable {
        case best, allGood
        var id: Self { self }
    }

    enum DateRange: String, CaseIterable, Identifiable {
        case any, month, year, custom
        var id: Self { self }
    }

    /// Which groups the sidebar lists: all, the ones not reviewed yet, or the close calls among those.
    enum GroupFilter: String, CaseIterable, Identifiable {
        case all, unreviewed, closeCalls
        var id: Self { self }
    }

    /// Where photos marked for deletion go when the user confirms.
    enum RemovalTarget: String, CaseIterable, Identifiable {
        case recentlyDeleted, album
        var id: Self { self }
    }

    /// What a finished cleanup achieved, for the celebration.
    struct CleanupSummary: Equatable {
        let deleted: Int
        let bytes: Int64
        let groups: Int
        let kept: Int
        var toAlbum = false
    }

    struct ScanProgress: Equatable {
        var total = 0
        var done = 0
        var downloading = false  // second pass: fetching iCloud previews
        var remainingInCloud = 0
    }

    /// Images at least this large count as full quality for iCloud status.
    static let fullPixel = 2048
    static let inspectPixel = 4096

    // MARK: Settings

    /// On a mock library (`-AusleseMock`), settings live apart so trying things never changes the real ones.
    static let defaults = MockSource.launchCount > 0 ? UserDefaults(suiteName: "eu.jonasrichter.auslese.mock")! : .standard

    var grouping = GroupingMode(rawValue: AppModel.defaults.string(forKey: "grouping") ?? "") ?? .balanced {
        didSet {
            AppModel.defaults.set(grouping.rawValue, forKey: "grouping")
            regroup()
        }
    }
    var keepSuggestion = KeepSuggestion(rawValue: AppModel.defaults.string(forKey: "keepSuggestion") ?? "") ?? .best {
        didSet {
            AppModel.defaults.set(keepSuggestion.rawValue, forKey: "keepSuggestion")
            loadSizes()
        }
    }
    var protectFavorites = AppModel.defaults.object(forKey: "protectFavorites") as? Bool ?? true {
        didSet {
            AppModel.defaults.set(protectFavorites, forKey: "protectFavorites")
            loadSizes()
        }
    }
    /// The user's say in ranking, per signal; learning builds on top. Stored by signal name.
    var priorities: [Signal: Priority] = {
        let stored = AppModel.defaults.dictionary(forKey: "priorities") as? [String: Int] ?? [:]
        return Dictionary(
            uniqueKeysWithValues: Signal.allCases.compactMap { signal in
                stored["\(signal)"].flatMap(Priority.init).map { (signal, $0) }
            })
    }()
    {
        didSet {
            AppModel.defaults.set(Dictionary(uniqueKeysWithValues: priorities.map { ("\($0.key)", $0.value.rawValue) }), forKey: "priorities")
            regroup()
        }
    }
    var removalTarget = RemovalTarget(rawValue: AppModel.defaults.string(forKey: "removalTarget") ?? "") ?? .recentlyDeleted {
        didSet { AppModel.defaults.set(removalTarget.rawValue, forKey: "removalTarget") }
    }
    var downloadForAnalysis = AppModel.defaults.object(forKey: "downloadForAnalysis") as? Bool ?? true {
        didSet { AppModel.defaults.set(downloadForAnalysis, forKey: "downloadForAnalysis") }
    }
    // The last scan selection is remembered so later launches go straight to review.
    var collectionID = AppModel.defaults.string(forKey: "collectionID") {
        didSet {
            AppModel.defaults.set(collectionID, forKey: "collectionID")
            scheduleRescan()
        }
    }
    var dateRange = DateRange(rawValue: AppModel.defaults.string(forKey: "dateRange") ?? "") ?? .any {
        didSet {
            AppModel.defaults.set(dateRange.rawValue, forKey: "dateRange")
            scheduleRescan()
        }
    }
    var customStart =
        AppModel.defaults.object(forKey: "customStart") as? Date
        ?? Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    {
        didSet {
            AppModel.defaults.set(customStart, forKey: "customStart")
            scheduleRescan()
        }
    }
    var customEnd = AppModel.defaults.object(forKey: "customEnd") as? Date ?? .now {
        didSet {
            AppModel.defaults.set(customEnd, forKey: "customEnd")
            scheduleRescan()
        }
    }
    var groupFilter = GroupFilter(rawValue: AppModel.defaults.string(forKey: "groupFilter") ?? "") ?? .all {
        didSet {
            AppModel.defaults.set(groupFilter.rawValue, forKey: "groupFilter")
            if let group = currentGroup, !isVisible(group) { select(visibleGroups.first?.id ?? group.id) }
        }
    }
    var hasCompletedOnboarding = AppModel.defaults.bool(forKey: "hasCompletedOnboarding") {
        didSet { AppModel.defaults.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding") }
    }

    // MARK: State

    private(set) var access = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    private(set) var collections: [PhotoCollection] = []
    private(set) var groups: [PhotoGroup] = []
    private(set) var progress: ScanProgress?
    private(set) var skippedInCloud = 0
    private(set) var availability: [String: Availability] = [:]
    private(set) var sizes: [String: Int64] = [:]
    private(set) var preferences = Preferences()
    private(set) var decisions: [String: Decision] = [:]
    /// Choices made in groups that aren't marked done yet. Not persisted.
    private var overrides: [String: Bool] = [:]
    private(set) var selection: String?
    var focusedPhoto: String?
    var layout = Layout.grid
    /// Compare: both photos zoom and pan together. Starts over with every group.
    var zoom = Zoom()
    var inspecting = false
    var confirming = false
    var errorMessage: String?
    var exportingLogs = false
    var celebration: CleanupSummary?
    /// True while the library is read or analyzed; the empty state waits for it.
    /// Starts true after onboarding because launch immediately loads the library.
    private(set) var isUpdating = AppModel.defaults.bool(forKey: "hasCompletedOnboarding")

    @ObservationIgnored let undoManager = UndoManager()
    @ObservationIgnored let source: any PhotoSource
    @ObservationIgnored private var store: Store?
    @ObservationIgnored private var assets: [String: PhotoAsset] = [:]
    @ObservationIgnored private var analyses: [String: PhotoAnalysis] = [:]
    @ObservationIgnored private var requestedSizes: Set<String> = []
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var libraryTask: Task<Void, Never>?
    @ObservationIgnored private var activation: NotificationCenter.ObservationToken?
    @ObservationIgnored private var rescanTask: Task<Void, Never>?
    @ObservationIgnored private var analyzedVersions: [String: Double] = [:]
    @ObservationIgnored private var updateGeneration = 0
    @ObservationIgnored private var refreshQueued = false
    @ObservationIgnored private var regroupTask: Task<Void, Never>?
    @ObservationIgnored private var persistence: Task<Void, Never>?
    @ObservationIgnored private var hasPruned = false

    init(source: any PhotoSource = PhotosLibrarySource()) {
        self.source = source
        if source is MockSource { access = .authorized }
    }

    var hasAccess: Bool { access == .authorized || access == .limited }
    var canAskForAccess: Bool { access == .notDetermined }
    var screen: Screen {
        !hasCompletedOnboarding ? .onboarding : !hasAccess ? .access : .review
    }
    var canReview: Bool { screen == .review && !confirming && celebration == nil && currentGroup != nil }
    var currentGroup: PhotoGroup? { groups.first { $0.id == selection } }
    /// The groups the sidebar shows under `groupFilter`, in the same order as `groups`.
    var visibleGroups: [PhotoGroup] { groupFilter == .all ? groups : groups.filter(isVisible) }

    func isVisible(_ group: PhotoGroup) -> Bool {
        switch groupFilter {
        case .all: true
        case .unreviewed: !isDone(group)
        case .closeCalls: !isDone(group) && group.isCloseCall
        }
    }

    var scope: ScanScope {
        let calendar = Calendar.current
        var scope = ScanScope(collectionID: collectionID)
        switch dateRange {
        case .any:
            break
        case .month:
            scope.start = calendar.date(byAdding: .day, value: -30, to: .now)
        case .year:
            scope.start = calendar.date(byAdding: .year, value: -1, to: .now)
        case .custom:
            scope.start = calendar.startOfDay(for: customStart)
            scope.end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: customEnd))
        }
        return scope
    }

    /// Per signal, the user's priority as a weight multiplier.
    var priorityFactors: [Double] { Signal.allCases.map { (priorities[$0] ?? .normal).factor } }
    var pendingRemoval: [String] { decisions.filter { !$0.value.committed && !$0.value.keep }.map(\.key).sorted() }
    var hasStagedDecisions: Bool { decisions.values.contains { !$0.committed } }
    var reviewedCount: Int { groups.count { isDone($0) } }

    var reclaimableBytes: Int64 {
        groups.reduce(0) { total, group in
            total + group.photos.reduce(0) { $0 + (keeps($1.id, in: group) ? 0 : sizes[$1.id] ?? 0) }
        }
    }

    func bytes(_ ids: some Sequence<String>) -> Int64 { ids.reduce(0) { $0 + (sizes[$1] ?? 0) } }

    /// Width over height of the photo as it appears (edits included); 4:3 until known.
    func aspectRatio(of id: String) -> CGFloat {
        guard let asset = assets[id], asset.pixelWidth > 0, asset.pixelHeight > 0 else { return 4 / 3 }
        return CGFloat(asset.pixelWidth) / CGFloat(asset.pixelHeight)
    }

    // MARK: Lifecycle

    func start() async {
        // Access can change in System Settings while Auslese is in the background.
        activation = NotificationCenter.default.addObserver(of: NSApp, for: .didBecomeActive) { [weak self] _ in
            self?.refreshAccess()
        }
        let info = Bundle.main.infoDictionary
        Log.app.info("Auslese \(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?")) started")
        do {
            // A mock library gets a fresh database per launch, so it never mixes with the real one.
            let store =
                try source is MockSource
                ? Store(directory: .temporaryDirectory.appending(path: "AusleseMock-\(UUID().uuidString)")) : Store.openDefault()
            self.store = store
            decisions = await store.decisions()
            preferences = await store.preferences()
        } catch {
            Log.store.error("Opening the database failed: \(error)")
            errorMessage = String(localized: .errorDatabase) + "\n\(error)"
        }
        Log.app.info(source is MockSource ? "Mock library, Photos untouched" : "Photos access: \(access.logName)")
        guard hasAccess else { return }
        collections = await source.collections()
        if let id = collectionID, !collections.contains(where: { $0.id == id }) { collectionID = nil }
        observeLibrary()
        if hasCompletedOnboarding, progress == nil, groups.isEmpty { update() }
    }

    func requestAccess() async {
        access = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        Log.app.notice("Photos access answered: \(access.logName)")
        if hasAccess { collections = await source.collections() }
    }

    func refreshAccess() {
        guard !(source is MockSource) else { return }
        let wasAllowed = hasAccess
        access = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if hasAccess, !wasAllowed {
            Log.app.notice("Photos access granted in System Settings: \(access.logName)")
            Task { collections = await source.collections() }
            observeLibrary()
            if hasCompletedOnboarding { update() }
        }
    }

    // MARK: Scanning

    /// Applies the configuration from the setup screen and starts over.
    func scan() {
        Log.scan.info(
            "Scan configured: \(collectionID == nil ? "all photos" : "one album"), \(dateRange.rawValue) time, \(grouping.rawValue) grouping")
        scanTask?.cancel()
        undoManager.removeAllActions()
        (groups, selection, focusedPhoto, skippedInCloud) = ([], nil, nil, 0)
        (analyses, analyzedVersions) = ([:], [:])
        refreshQueued = false
        update()
    }

    /// The last onboarding step: from here on scanning runs continuously.
    func finishOnboarding() {
        hasCompletedOnboarding = true
        if hasAccess { scan() }
    }

    /// Configuration changed in Settings: start over once the user stops clicking.
    private func scheduleRescan() {
        guard hasCompletedOnboarding, hasAccess else { return }
        rescanTask?.cancel()
        rescanTask = Task {
            try? await Task.sleep(for: .seconds(0.6))
            if !Task.isCancelled { scan() }
        }
    }

    /// Brings groups up to date with the library without disturbing the review.
    func refresh() {
        guard hasAccess, hasCompletedOnboarding else { return }
        if scanTask != nil { refreshQueued = true } else { update() }
    }

    func stopScan() {
        scanTask?.cancel()
        scanTask = nil
        isUpdating = false
        progress = nil
        regroup()
    }

    /// Re-reads the library, analyzes what's new or edited, drops what's gone.
    private func update() {
        updateGeneration += 1
        let generation = updateGeneration
        let scope = scope
        isUpdating = true
        scanTask = Task {
            await runUpdate(scope: scope)
            guard generation == updateGeneration else { return }
            if !hasPruned, !Task.isCancelled {
                hasPruned = true
                Task(priority: .background) { await pruneCache() }
            }
            scanTask = nil
            isUpdating = false
            if refreshQueued {
                refreshQueued = false
                refresh()
            }
        }
    }

    private func runUpdate(scope: ScanScope) async {
        let started = ContinuousClock.now
        let interval = Log.signposter.beginInterval("Update")
        defer { Log.signposter.endInterval("Update", interval) }
        let list = await source.assets(in: scope)
        guard !Task.isCancelled else { return }
        assets = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        analyses = analyses.filter { assets[$0.key] != nil }

        var todo: [PhotoAsset] = []
        var cached: [String: (version: Double, analysis: PhotoAnalysis)]?
        for asset in list where analyses[asset.id] == nil || analyzedVersions[asset.id] != asset.version {
            if cached == nil { cached = await store?.analyses() ?? [:] }
            if let hit = cached?[asset.id], hit.version == asset.version {
                (analyses[asset.id], analyzedVersions[asset.id]) = (hit.analysis, hit.version)
            } else {
                todo.append(asset)
            }
        }
        guard !Task.isCancelled else { return }
        Log.scan.info("Library read: \(list.count) photos, \(list.count - todo.count) cached, \(todo.count) to analyze (\(started.elapsed))")
        if !todo.isEmpty { progress = ScanProgress(total: list.count, done: list.count - todo.count) }
        await rebuildGroups()  // cached groups show before new photos are analyzed
        guard !todo.isEmpty else { return }

        // Local photos first; iCloud-only ones afterwards as small previews, if allowed.
        let inCloud = await analyze(todo, allowNetwork: false)
        if downloadForAnalysis, !inCloud.isEmpty, !Task.isCancelled {
            progress?.downloading = true
            progress?.remainingInCloud = inCloud.count
            _ = await analyze(inCloud, allowNetwork: true)
        }
        guard !Task.isCancelled else { return }
        skippedInCloud = inCloud.count { analyses[$0.id] == nil }
        let failed = todo.count { analyses[$0.id] == nil } - skippedInCloud
        let analyzed = todo.count - failed - skippedInCloud
        Log.scan.info("Analyzed \(analyzed) (\(inCloud.count) in iCloud, \(skippedInCloud) skipped, \(failed) failed) in \(started.elapsed)")
        progress = nil
        await rebuildGroups()  // finish only once groups are on screen
    }

    /// Once per launch: forget cached analyses of photos that left the library (deleted, or outside a limited selection).
    private func pruneCache() async {
        guard let store else { return }
        let cached = await store.analyzedIDs()
        let existing = await source.existing(cached)
        guard !existing.isEmpty || cached.isEmpty else {
            Log.store.notice("Skipped pruning: none of \(cached.count) cached photos were found")  // more likely a Photos hiccup
            return
        }
        let removed = await store.removeAnalyses(Set(cached).subtracting(existing))
        Log.store.info("Cache: \(cached.count - removed) analyses kept, \(removed) of removed photos pruned")
    }

    /// Library changes (new photos, edits, deletions, iCloud sync) arrive in bursts; settle, then update.
    private func observeLibrary() {
        guard libraryTask == nil else { return }
        libraryTask = Task {
            var settle: Task<Void, Never>?
            for await _ in source.changes() {
                Log.photos.debug("Library changed")
                settle?.cancel()
                settle = Task {
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled { refresh() }
                }
            }
        }
    }

    /// Returns the photos that are only in iCloud.
    private func analyze(_ todo: [PhotoAsset], allowNetwork: Bool) async -> [PhotoAsset] {
        guard let store, !todo.isEmpty else { return [] }
        var inCloud: [PhotoAsset] = []
        var lastRegroup = ContinuousClock.now
        for await event in Pipeline.run(todo, source: source, store: store, allowNetwork: allowNetwork) {
            switch event {
            case .analyzed(let id, let analysis):
                analyses[id] = analysis
                analyzedVersions[id] = assets[id]?.version
                progress?.done += 1
                if allowNetwork {
                    availability[id] = .iCloud
                    progress?.remainingInCloud -= 1
                }
            case .inCloud(let asset):
                inCloud.append(asset)
                availability[asset.id] = .iCloud
            case .downloading(let id, let value):
                availability[id] = .downloading(value)
            case .failed(let id):
                progress?.done += 1
                if allowNetwork {
                    availability[id] = .failed
                    progress?.remainingInCloud -= 1
                }
            }
            if ContinuousClock.now - lastRegroup > .seconds(3) {
                regroup()
                lastRegroup = .now
            }
        }
        return inCloud
    }

    private func regroup() {
        regroupTask?.cancel()
        regroupTask = Task { await rebuildGroups() }
    }

    private func rebuildGroups() async {
        let started = ContinuousClock.now
        let (assets, analyses, mode, preferences, factors) = (assets, analyses, grouping, preferences, priorityFactors)
        let settled = Set(decisions.filter(\.value.committed).keys)
        let groups = await Self.makeGroups(
            assets: assets, analyses: analyses, mode: mode, bias: preferences.groupingBias,
            weights: zip(preferences.weights, factors).map(*), settled: settled)
        guard !Task.isCancelled else { return }
        Log.scan.debug("Grouped \(analyses.count) photos into \(groups.count) groups in \(started.elapsed)")
        self.groups = groups
        repairSelection()
        loadSizes()
    }

    /// Groups that still contain a photo without a final decision, newest first.
    @concurrent
    nonisolated private static func makeGroups(
        assets: [String: PhotoAsset], analyses: [String: PhotoAnalysis], mode: GroupingMode,
        bias: Double, weights: [Double], settled: Set<String>
    ) async -> [PhotoGroup] {
        let items = analyses.compactMap { id, analysis in
            assets[id].map { Grouper.Item(asset: $0, print: analysis.featurePrint, faces: analysis.signals.faceCount) }
        }
        let clusters = Log.signposter.withIntervalSignpost("Group", "\(items.count) photos") {
            Grouper.cluster(items, mode: mode, bias: Float(bias))
        }
        let ranking = Log.signposter.beginInterval("Rank", "\(clusters.count) groups")
        defer { Log.signposter.endInterval("Rank", ranking) }
        return
            clusters
            .filter { $0.ids.contains { !settled.contains($0) } }
            .map { cluster in
                let members = cluster.ids.compactMap { id in assets[id].flatMap { a in analyses[id].map { (asset: a, signals: $0.signals) } } }
                return PhotoGroup(
                    id: cluster.ids[0], kind: cluster.kind, date: members.first?.asset.creationDate,
                    photos: Ranker.rank(members, weights: weights))
            }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    /// Groups are rebuilt while scanning; keep the user on the photo they were looking at.
    private func repairSelection() {
        if currentGroup == nil {
            selection = (groups.first { $0.photos.contains { $0.id == focusedPhoto } } ?? visibleGroups.first ?? groups.first)?.id
        }
        if let group = currentGroup, !group.photos.contains(where: { $0.id == focusedPhoto }) {
            focusedPhoto = group.photos.first?.id
        }
    }

    private func loadSizes() {
        let wanted = groups.flatMap { group in group.photos.filter { !keeps($0.id, in: group) }.map(\.id) } + pendingRemoval
        let missing = Set(wanted).subtracting(requestedSizes)
        guard !missing.isEmpty else { return }
        requestedSizes.formUnion(missing)
        Task {
            let fetched = await source.fileSizes(for: Array(missing))
            sizes.merge(fetched) { $1 }
        }
    }

    // MARK: Images

    /// Local first; downloads from iCloud only when the user is looking at the photo.
    /// Returns `nil` when the photo can't be loaded or the caller's task was cancelled.
    func image(_ id: String, maxPixel: Int) async -> CGImage? {
        switch await source.image(for: id, maxPixel: maxPixel, allowNetwork: false, progress: nil) {
        case .image(let image):
            if maxPixel >= Self.fullPixel { availability[id] = .local }
            return image
        case .cancelled:
            return nil
        case .inCloud, .failed:
            break
        }
        guard !Task.isCancelled else { return nil }
        availability[id] = .downloading(0)
        let result = await source.image(for: id, maxPixel: maxPixel, allowNetwork: true) { value in
            Task { @MainActor in
                if case .downloading = self.availability[id] { self.availability[id] = .downloading(value) }
            }
        }
        guard case .image(let image) = result else {
            if case .cancelled = result { availability[id] = .iCloud } else { availability[id] = .failed }  // scrolling away isn't failing
            return nil
        }
        availability[id] = maxPixel >= Self.fullPixel ? .local : .iCloud
        return image
    }

    // MARK: Decisions

    func keeps(_ id: String, in group: PhotoGroup) -> Bool {
        overrides[id] ?? decisions[id]?.keep ?? suggestsKeeping(id, in: group)
    }

    /// Before the user decides: the best photo, every Good one if chosen, and favorites if protected.
    func suggestsKeeping(_ id: String, in group: PhotoGroup) -> Bool {
        if group.photos.first?.id == id { return true }
        if protectFavorites, assets[id]?.isFavorite == true { return true }
        return keepSuggestion == .allGood && group.photos.first { $0.id == id }?.standing == .good
    }

    func isDone(_ group: PhotoGroup) -> Bool { group.photos.allSatisfy { decisions[$0.id] != nil } }

    func setKeep(_ keep: Bool, photo: String? = nil) {
        guard let group = currentGroup, let id = photo ?? focusedPhoto else { return }
        registerUndo(group, name: keep ? "Keep" : "Delete")
        if isDone(group) {
            write([id: Decision(keep: keep, committed: false)])
        } else {
            overrides[id] = keep
        }
        loadSizes()
    }

    /// Marks the current group as reviewed with its current choices and moves on.
    func accept() {
        guard let group = currentGroup else { return }
        registerUndo(group, name: "Done")
        var changes: [String: Decision?] = [:]
        for photo in group.photos {
            let keep = keeps(photo.id, in: group)
            if decisions[photo.id] != Decision(keep: keep, committed: true) {
                changes[photo.id] = Decision(keep: keep, committed: false)
            }
            overrides[photo.id] = nil
        }
        write(changes)
        let rest = groups.drop { $0.id != group.id }.dropFirst() + groups.prefix { $0.id != group.id }
        if let next = rest.first(where: { !isDone($0) && isVisible($0) }) { select(next.id) }
    }

    /// Back to the suggestion; forgets choices that weren't applied yet.
    func reset() {
        guard let group = currentGroup else { return }
        registerUndo(group, name: "Reset")
        var changes: [String: Decision?] = [:]
        for photo in group.photos {
            overrides[photo.id] = nil
            if decisions[photo.id]?.committed == false { changes.updateValue(nil, forKey: photo.id) }
        }
        write(changes)
    }

    /// Change a staged decision from the confirmation sheet; `nil` flips it.
    func setStaged(_ id: String, keep: Bool? = nil) {
        guard let decision = decisions[id], !decision.committed else { return }
        let keep = keep ?? !decision.keep
        guard keep != decision.keep else { return }
        write([id: Decision(keep: keep, committed: false)])
    }

    /// Moves staged deletions to Recently Deleted (or the review album), then learns from every finished group.
    func commit() async {
        let removal = pendingRemoval
        let toAlbum = removalTarget == .album
        let freed = toAlbum ? 0 : bytes(removal)
        let kept = decisions.values.count { !$0.committed && $0.keep }
        do {
            if toAlbum {
                try await source.collect(removal, inAlbum: String(localized: .albumTitle))
            } else {
                try await source.remove(removal)
            }
        } catch {
            Log.review.error("Deleting \(removal.count) photos failed: \(error)")
            if (error as? PHPhotosError)?.code != .userCancelled {
                errorMessage =
                    String(localized: .errorDeleteFailed) + "\n\(error.localizedDescription)"
            }
            return
        }

        let finished = groups.filter { isDone($0) && $0.photos.contains { decisions[$0.id]?.committed == false } }
        for group in finished {
            let members = group.photos.compactMap { photo in
                assets[photo.id].flatMap { asset in analyses[photo.id].map { (asset: asset, signals: $0.signals) } }
            }
            guard members.count == group.photos.count else { continue }
            preferences.learn(
                features: Ranker.features(members), kept: group.photos.map { decisions[$0.id]?.keep ?? true }, factors: priorityFactors)
        }
        var changes: [String: Decision?] = [:]
        for (id, decision) in decisions where !decision.committed { changes[id] = Decision(keep: decision.keep, committed: true) }
        write(changes)
        if !toAlbum { for id in removal { (assets[id], analyses[id], availability[id]) = (nil, nil, nil) } }
        let preferences = preferences
        Task { await store?.save(preferences) }
        undoManager.removeAllActions()
        Log.review.info(
            "Applied: \(removal.count) photos to \(toAlbum ? "the review album" : "Recently Deleted"), \(kept) kept, learned from \(finished.count) groups"
        )
        confirming = false
        celebration = CleanupSummary(deleted: removal.count, bytes: freed, groups: finished.count, kept: kept, toAlbum: toAlbum)
        regroup()
    }

    private func write(_ changes: [String: Decision?]) {
        guard !changes.isEmpty else { return }
        for (id, decision) in changes { decisions[id] = decision }
        let (store, previous) = (store, persistence)
        persistence = Task {
            await previous?.value  // keep writes in order
            await store?.setDecisions(changes)
        }
    }

    private func registerUndo(_ group: PhotoGroup, name: String) {
        registerUndo(ids: group.photos.map(\.id), groupID: group.id, name: name)
    }

    private func registerUndo(ids: [String], groupID: String, name: String) {
        let savedOverrides = ids.map { overrides[$0] }
        let savedDecisions = ids.map { decisions[$0] }
        undoManager.registerUndo(withTarget: self) { model in
            model.registerUndo(ids: ids, groupID: groupID, name: name)  // makes it redoable
            var changes: [String: Decision?] = [:]
            for (index, id) in ids.enumerated() {
                model.overrides[id] = savedOverrides[index]
                if model.decisions[id] != savedDecisions[index] { changes.updateValue(savedDecisions[index], forKey: id) }
            }
            model.write(changes)
            if model.groups.contains(where: { $0.id == groupID }) { model.selection = groupID }
        }
        undoManager.setActionName(name)
    }
}

extension AppModel {
    // MARK: Navigation

    func select(_ id: String?) {
        selection = id
        focusedPhoto = currentGroup?.photos.first?.id
        zoom = Zoom()
    }

    func moveGroup(_ delta: Int) {
        let visible = visibleGroups
        guard !visible.isEmpty else { return }
        if let index = visible.firstIndex(where: { $0.id == selection }) {
            select(visible[min(max(0, index + delta), visible.count - 1)].id)
        } else {
            // The filter hides the current group (it was just marked done): step to its nearest visible neighbor.
            let index = groups.firstIndex { $0.id == selection } ?? 0
            let neighbor = delta > 0 ? groups[index...].first(where: isVisible) : groups[...index].last(where: isVisible)
            select((neighbor ?? visible[0]).id)
        }
    }

    func movePhoto(_ delta: Int) {
        guard let photos = currentGroup?.photos, let index = photos.firstIndex(where: { $0.id == focusedPhoto }) else { return }
        focusedPhoto = photos[min(max(0, index + delta), photos.count - 1)].id
    }

    // MARK: Settings actions

    func resetLearning() {
        preferences = Preferences()
        let preferences = preferences
        Task { await store?.save(preferences) }
        regroup()
    }

    func forgetHistory() {
        decisions = [:]
        overrides = [:]
        undoManager.removeAllActions()
        let (store, previous) = (store, persistence)
        persistence = Task {
            await previous?.value
            await store?.forgetDecisions()
        }
        regroup()
    }
}

extension PHAuthorizationStatus {
    /// A stable name for logs.
    var logName: String {
        switch self {
        case .notDetermined: "not determined"
        case .restricted: "restricted"
        case .denied: "denied"
        case .authorized: "full"
        case .limited: "limited"
        @unknown default: "unknown"
        }
    }
}

extension ContinuousClock.Instant {
    /// Time since this instant, for logs ("1.24 sec").
    var elapsed: String {
        (.now - self).formatted(.units(allowed: [.seconds, .milliseconds], width: .abbreviated, fractionalPart: .show(length: 0)))
    }
}

extension AppModel {
    /// A model showing `PreviewSource`'s groups, for SwiftUI previews. Never touches Photos or disk.
    static func preview(staged: Bool = false, empty: Bool = false) -> AppModel {
        let model = AppModel(source: PreviewSource())
        model.isUpdating = false
        guard !empty else { return model }
        model.assets = Dictionary(uniqueKeysWithValues: PreviewSource.assets.map { ($0.id, $0) })
        model.groups = PreviewSource.groups
        model.sizes = Dictionary(uniqueKeysWithValues: PreviewSource.assets.map { ($0.id, 3_400_000) })
        model.select(PreviewSource.groups.first?.id)
        if staged {
            for photo in PreviewSource.groups[0].photos { model.decisions[photo.id] = Decision(keep: photo.standing == .best, committed: false) }
        }
        Task { model.collections = await model.source.collections() }
        return model
    }
}
