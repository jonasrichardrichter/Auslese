//
//  AppModel.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import OSLog
import SwiftUI

/// App state and flow: scan → group → review → confirm. Owns decisions and undo.
@Observable
final class AppModel {
    enum Screen { case onboarding, access, review }
    enum Layout { case grid, compare }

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

    /// Tests run inside the app; their settings and data stay apart from the real ones.
    static let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    /// On a mock library (`-AusleseMock`) or under tests, settings live apart so trying things never changes the real ones.
    static let defaults =
        MockSource.launchCount > 0
        ? UserDefaults(suiteName: "eu.jonasrichter.auslese.mock")!
        : isTesting ? UserDefaults(suiteName: "eu.jonasrichter.auslese.tests")! : .standard

    /// Development only, set in Debug builds by `-AusleseTestRun YES` or Developer → Test Run: confirming keeps every photo
    /// and records each finished group (`Store.record`), for tuning grouping and ranking on a real library.
    var isTestRun = false

    /// Saved on every change, and every change takes effect right away.
    var settings: AppSettings {
        didSet {
            settings.save(to: AppModel.defaults)
            let old = oldValue
            if settings.grouping != old.grouping || settings.findMisfires != old.findMisfires { regroup() }
            if (settings.collectionID, settings.dateRange, settings.customStart, settings.customEnd)
                != (old.collectionID, old.dateRange, old.customStart, old.customEnd)
            {
                scheduleRescan()
            }
            if settings.downloadForAnalysis, !old.downloadForAnalysis {
                analyzedVersions = analyzedVersions.filter { analyses[$0.key] != nil }  // skipped photos get another chance
                refresh()
            }
            if (settings.groupFilter, settings.groupKind, filtersFun) != (old.groupFilter, old.groupKind, old.onlyFun && old.keepFun),
                let group = currentGroup, !isVisible(group)
            {
                select(visibleGroups.first?.id ?? group.id)
            }
        }
    }

    // MARK: State

    private(set) var access: PhotoAccess
    private(set) var collections: [PhotoCollection] = []
    private(set) var groups: [PhotoGroup] = []
    private(set) var progress: ScanProgress?
    /// iCloud-only photos left unanalyzed because downloading for analysis is off.
    var skippedInCloud: Int { skipped.count }
    private var skipped: Set<String> = []
    private(set) var availability: [String: Availability] = [:]
    private(set) var sizes: [String: Int64] = [:]
    private(set) var preferences = Preferences()
    private(set) var decisions: [String: Decision] = [:]
    /// The personal style, once enough groups are finished; `styleGroups` counts those so far.
    private(set) var style: StyleModel?
    private(set) var styleGroups = 0
    /// How often the latest finished photo groups kept exactly the suggestion, and the ones before them.
    private(set) var agreement = (latest: Agreement(), before: Agreement())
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
    var celebration: Cleanup?
    /// The Edit menu's titles, such as "Undo Keep"; `nil` when there is nothing to undo or redo.
    private(set) var undoTitle: String?
    private(set) var redoTitle: String?
    /// True while the library is read or analyzed; the empty state waits for it.
    /// Starts true after onboarding because launch immediately loads the library.
    private(set) var isUpdating: Bool

    @ObservationIgnored let undoManager = UndoManager()
    @ObservationIgnored let source: any PhotoSource
    @ObservationIgnored private(set) var store: Store?
    @ObservationIgnored private(set) var assets: [String: PhotoAsset] = [:]
    @ObservationIgnored private(set) var analyses: [String: PhotoAnalysis] = [:]
    @ObservationIgnored private var requestedSizes: Set<String> = []
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var libraryTask: Task<Void, Never>?
    @ObservationIgnored private var activation: NotificationCenter.ObservationToken?
    @ObservationIgnored private var rescanTask: Task<Void, Never>?
    @ObservationIgnored private var analyzedVersions: [String: Double] = [:]
    @ObservationIgnored private var updateGeneration = 0
    @ObservationIgnored private var refreshQueued = false
    @ObservationIgnored private var regroupTask: Task<Void, Never>?
    @ObservationIgnored private var trainTask: Task<Void, Never>?
    @ObservationIgnored private var memo = Grouper.Memo()
    @ObservationIgnored private var persistence: Task<Void, Never>?
    @ObservationIgnored private var hasPruned = false

    /// `store` is for tests; the app opens its own in `start()`.
    init(
        source: any PhotoSource = PhotosLibrarySource(), settings: AppSettings = AppSettings(defaults: AppModel.defaults), store: Store? = nil
    ) {
        self.source = source
        self.settings = settings
        self.store = store
        isUpdating = settings.hasCompletedOnboarding
        access = source.access()
    }

    var hasAccess: Bool { access == .authorized || access == .limited }
    var canAskForAccess: Bool { access == .notDetermined }
    var screen: Screen {
        !settings.hasCompletedOnboarding ? .onboarding : !hasAccess ? .access : .review
    }
    var canReview: Bool { screen == .review && !confirming && celebration == nil && currentGroup != nil }
    var currentGroup: PhotoGroup? { groups.first { $0.id == selection } }
    /// The groups the sidebar shows under `groupFilter`, `groupKind` and `onlyFun`, in `groupSort`'s order.
    var visibleGroups: [PhotoGroup] { orderedGroups.filter(isVisible) }

    /// Every group in `groupSort`'s order. Ties keep the grouper's order, newest first.
    var orderedGroups: [PhotoGroup] {
        let key: (PhotoGroup) -> Int64
        switch settings.groupSort {
        case .newest: return groups
        case .oldest: return groups.reversed()
        // What the group frees beyond its best photo: unlike the staged decisions, it doesn't change while reviewing.
        case .mostSpace: key = { $0.photos.dropFirst().reduce(0) { $0 + (self.sizes[$1.id] ?? 0) } }
        case .mostPhotos: key = { Int64($0.photos.count) }
        }
        let keys = groups.map(key)
        return groups.indices.sorted { keys[$0] != keys[$1] ? keys[$0] > keys[$1] : $0 < $1 }.map { groups[$0] }
    }

    /// Only groups with a fun shot, while fun shots are marked at all.
    var filtersFun: Bool { settings.onlyFun && settings.keepFun }
    /// Whether the sidebar hides any group.
    var isFiltering: Bool { settings.groupFilter != .all || settings.groupKind != nil || filtersFun }

    func isVisible(_ group: PhotoGroup) -> Bool {
        if let kind = settings.groupKind, group.kind != kind { return false }
        if filtersFun, !group.photos.contains(where: \.isFun) { return false }
        switch settings.groupFilter {
        case .all: return true
        case .unreviewed: return !isDone(group)
        case .closeCalls: return !isDone(group) && group.isCloseCall
        case .reviewed: return isDone(group)
        }
    }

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
            let mock = MockSource.launchCount > 0
            let store =
                try self.store
                ?? (mock ? Store(directory: .temporaryDirectory.appending(path: "AusleseMock-\(UUID().uuidString)")) : Store.openDefault())
            self.store = store
            decisions = await store.decisions()
            preferences = await store.preferences()
            retrain()
        } catch {
            Log.store.error("Opening the database failed: \(error)")
            errorMessage = String(localized: .errorDatabase) + "\n\(error)"
        }
        if isTestRun { Log.app.notice("Test run: confirming keeps every photo and records the choices") }
        Log.app.info("Library access: \(access.rawValue)")
        guard hasAccess else { return }
        collections = await source.collections()
        if let id = settings.collectionID, !collections.contains(where: { $0.id == id }) { settings.collectionID = nil }
        observeLibrary()
        if settings.hasCompletedOnboarding, progress == nil, groups.isEmpty { update() }
    }

    func requestAccess() async {
        access = await source.requestAccess()
        Log.app.notice("Library access answered: \(access.rawValue)")
        if hasAccess { collections = await source.collections() }
    }

    func refreshAccess() {
        let wasAllowed = hasAccess
        access = source.access()
        if hasAccess, !wasAllowed {
            Log.app.notice("Library access granted in System Settings: \(access.rawValue)")
            Task { collections = await source.collections() }
            observeLibrary()
            if settings.hasCompletedOnboarding { update() }
        }
    }

    // MARK: Scanning

    /// Applies the configuration from the setup screen and starts over.
    func scan() {
        let album = settings.collectionID == nil ? "all photos" : "one album"
        Log.scan.info("Scan configured: \(album), \(settings.dateRange.rawValue) time, \(settings.grouping.rawValue) grouping")
        scanTask?.cancel()
        undoManager.removeAllActions()
        updateUndoTitles()
        regroupTask?.cancel()
        (groups, selection, focusedPhoto, skipped) = ([], nil, nil, [])
        (analyses, analyzedVersions) = ([:], [:])
        refreshQueued = false
        update()
    }

    /// The last onboarding step: from here on scanning runs continuously.
    func finishOnboarding() {
        settings.hasCompletedOnboarding = true
        if hasAccess { scan() }
    }

    /// Configuration changed in Settings: start over once the user stops clicking.
    private func scheduleRescan() {
        guard settings.hasCompletedOnboarding, hasAccess else { return }
        rescanTask?.cancel()
        rescanTask = Task {
            try? await Task.sleep(for: .seconds(0.6))
            if !Task.isCancelled { scan() }
        }
    }

    /// Brings groups up to date with the library without disturbing the review.
    func refresh() {
        guard hasAccess, settings.hasCompletedOnboarding else { return }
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
        let scope = settings.scope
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
        analyzedVersions = analyzedVersions.filter { assets[$0.key] != nil }  // a photo restored later is looked at again

        skipped.formIntersection(assets.keys)

        // Photos not seen at this version yet. Skipped and failed ones count as seen: they wait for an edit,
        // a new scan or the download switch, not for every library change.
        let unseen = list.filter { analyzedVersions[$0.id] != $0.version }
        // A library change brings a few photos: read just their rows. A first scan reads the whole cache at once.
        let cached = unseen.isEmpty ? [:] : await store?.analyses(unseen.count < 2000 ? unseen.map(\.id) : nil) ?? [:]
        var todo: [PhotoAsset] = []
        for asset in unseen {
            if let hit = cached[asset.id], hit.version == asset.version {
                (analyses[asset.id], analyzedVersions[asset.id]) = (hit.analysis, hit.version)
            } else {
                todo.append(asset)
            }
        }
        guard !Task.isCancelled else { return }
        Log.scan.info("Library read: \(list.count) photos, \(list.count - todo.count) cached, \(todo.count) to analyze (\(started.elapsed))")
        if !todo.isEmpty { progress = ScanProgress(total: list.count, done: list.count - todo.count) }
        await regroupNow()  // cached groups show before new photos are analyzed
        guard !todo.isEmpty else { return }

        // Local photos first; iCloud-only ones afterwards as small previews, if allowed.
        let inCloud = await analyze(todo, allowNetwork: false)
        if settings.downloadForAnalysis, !inCloud.isEmpty, !Task.isCancelled {
            progress?.downloading = true
            progress?.remainingInCloud = inCloud.count
            _ = await analyze(inCloud, allowNetwork: true)
        }
        guard !Task.isCancelled else { return }
        for asset in todo where analyses[asset.id] == nil { analyzedVersions[asset.id] = asset.version }
        let skippedNow = inCloud.filter { analyses[$0.id] == nil }.map(\.id)
        skipped = skipped.subtracting(todo.map(\.id)).union(skippedNow)
        let failed = todo.count { analyses[$0.id] == nil } - skippedNow.count
        let analyzed = todo.count - failed - skippedNow.count
        Log.scan.info("Analyzed \(analyzed) (\(inCloud.count) in iCloud, \(skippedNow.count) skipped, \(failed) failed) in \(started.elapsed)")
        progress = nil
        await regroupNow()  // finish only once groups are on screen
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
                memo.copies.forget(id)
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

    /// The one way groups are rebuilt: a newer pass cancels the older one, so a slow old pass never wins.
    private func regroup() {
        regroupTask?.cancel()
        regroupTask = Task { await rebuildGroups() }
    }

    private func regroupNow() async {
        regroup()
        await regroupTask?.value
    }

    private func rebuildGroups() async {
        let started = ContinuousClock.now
        let (assets, analyses, mode, preferences) = (assets, analyses, settings.grouping, preferences)
        let settled = Set(decisions.filter(\.value.committed).keys)
        let (groups, memo) = await Grouper.rankedGroups(
            assets: assets, analyses: analyses, mode: mode, bias: preferences.groupingBias,
            weights: preferences.weights, settled: settled, memo: self.memo, style: style,
            misfires: settings.findMisfires ? preferences.misfireStrictness : nil)
        self.memo.copies = memo.copies  // still right if this pass was superseded, and the next one needn't search again
        guard !Task.isCancelled else { return }
        self.memo.styleScores = memo.styleScores
        Log.scan.debug("Grouped \(analyses.count) photos into \(groups.count) groups in \(started.elapsed)")
        self.groups = groups
        repairSelection()
        loadSizes()
    }

    private func repairSelection() {
        if currentGroup == nil {
            selection = (groups.first { $0.photos.contains { $0.id == focusedPhoto } } ?? visibleGroups.first ?? groups.first)?.id
        }
        if let group = currentGroup, !group.photos.contains(where: { $0.id == focusedPhoto }) {
            focusedPhoto = group.photos.first?.id
        }
    }

    /// File sizes of `ids`, or of every photo but each group's best (that one once it is set to go), kept or not:
    /// sorting by space needs them too. Each is asked for once.
    private func loadSizes(_ ids: [String]? = nil) {
        let wanted =
            ids ?? groups.flatMap { group in group.photos.filter { $0.id != group.photos.first?.id || !keeps($0.id, in: group) }.map(\.id) }
            + pendingRemoval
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

    /// Before the user decides: the best photo, every Good one if chosen, favorites if protected, the fun shot if wanted
    /// and a whole exposure bracket if wanted.
    func suggestsKeeping(_ id: String, in group: PhotoGroup) -> Bool {
        if group.kind == .misfire { return false }  // favorites never are one
        if group.photos.first?.id == id { return true }
        if group.kind == .bracket, settings.keepBrackets { return true }
        if settings.protectFavorites, assets[id]?.isFavorite == true { return true }
        let photo = group.photos.first { $0.id == id }
        if settings.keepFun, photo?.isFun == true { return true }
        return settings.keepSuggestion == .allGood && photo?.standing == .good
    }

    /// The fun shot's chip and spoken hint show only while it is kept for being fun.
    func showsFun(_ photo: RankedPhoto) -> Bool { settings.keepFun && photo.isFun }

    /// Signals whose reasons say Auslese learned them from the user: the personal style, and whatever the user's
    /// choices made matter more.
    func learned(in group: PhotoGroup) -> Set<Signal> { group.kind.teaches ? preferences.learned.union([.style]) : [] }

    func isDone(_ group: PhotoGroup) -> Bool { group.photos.allSatisfy { decisions[$0.id] != nil } }

    func setKeep(_ keep: Bool, photo: String? = nil) {
        guard let group = currentGroup, let id = photo ?? focusedPhoto else { return }
        registerUndo(group, name: String(localized: keep ? .actionKeep : .actionDelete))
        if isDone(group) {
            write([id: Decision(keep: keep, committed: false)])
        } else {
            overrides[id] = keep
        }
        loadSizes([id])
    }

    /// Marks the current group as reviewed with its current choices and moves on.
    func accept() {
        guard let group = currentGroup else { return }
        registerUndo(group, name: String(localized: .actionDone))
        var changes: [String: Decision?] = [:]
        for photo in group.photos {
            let keep = keeps(photo.id, in: group)
            if decisions[photo.id] != Decision(keep: keep, committed: true) {
                changes[photo.id] = Decision(keep: keep, committed: false)
            }
            overrides[photo.id] = nil
        }
        write(changes)
        let ordered = orderedGroups
        let rest = ordered.drop { $0.id != group.id }.dropFirst() + ordered.prefix { $0.id != group.id }
        if let next = rest.first(where: { !isDone($0) && isVisible($0) }) { select(next.id) }
    }

    /// Back to the suggestion; forgets choices that weren't applied yet.
    func reset() {
        guard let group = currentGroup else { return }
        registerUndo(group, name: String(localized: .actionReset))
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

    /// Moves staged deletions to Recently Deleted (or the review album; in a test run nowhere), then learns from every finished group.
    func commit() async {
        let removal = pendingRemoval
        let toAlbum = settings.removalTarget == .album
        let removes = !toAlbum && !isTestRun
        let freed = removes ? bytes(removal) : 0
        let kept = decisions.values.count { !$0.committed && $0.keep }
        do {
            if toAlbum, !isTestRun {
                try await source.collect(removal, inAlbum: String(localized: .albumTitle))
            } else if removes {
                try await source.remove(removal)
            }
        } catch {
            Log.review.error("Deleting \(removal.count) photos failed: \(error)")
            if !(error is CancellationError) {
                errorMessage =
                    String(localized: .errorDeleteFailed) + "\n\(error.localizedDescription)"
            }
            return
        }

        let finished = groups.filter { isDone($0) && $0.photos.contains { decisions[$0.id]?.committed == false } }
        let choices = isTestRun ? finished.compactMap(choice) : []
        func followed(_ group: PhotoGroup) -> Bool { group.photos.allSatisfy { decisions[$0.id]?.keep == suggestsKeeping($0.id, in: group) } }
        let examples = finished.filter(\.kind.teaches).compactMap { group -> Example? in
            let members = group.photos.compactMap { Grouper.member($0.id, assets: assets, analyses: analyses, styleScores: memo.styleScores) }
            guard members.count == group.photos.count else { return nil }
            let kept = group.photos.map { decisions[$0.id]?.keep ?? true }
            preferences.learn(kept: kept)
            return Example(
                features: Ranker.features(members), kept: kept, prints: group.photos.compactMap { analyses[$0.id]?.featurePrint },
                corrected: !followed(group))
        }
        let agreed = finished.count(where: followed)
        for group in finished where group.kind == .misfire { preferences.learn(misfires: group.photos.map { decisions[$0.id]?.keep ?? true }) }
        var changes: [String: Decision?] = [:]
        for (id, decision) in decisions where !decision.committed { changes[id] = Decision(keep: decision.keep, committed: true) }
        write(changes)
        if removes { for id in removal { (assets[id], analyses[id], analyzedVersions[id], availability[id]) = (nil, nil, nil, nil) } }
        undoManager.removeAllActions()
        updateUndoTitles()
        let target = isTestRun ? "nowhere (test run, \(choices.count) groups recorded)" : toAlbum ? "the review album" : "Recently Deleted"
        Log.review.info("Applied: \(removal.count) photos to \(target), \(kept) kept, learned from \(finished.count) groups")
        confirming = false
        let cleanup = Cleanup(
            deleted: isTestRun ? 0 : removal.count, bytes: freed, groups: finished.count, kept: kept, agreed: agreed, toAlbum: toAlbum)
        celebration = cleanup
        regroup()
        // Saved after the sheet closed, and awaited, so whoever awaits commit() finds everything on disk.
        let (store, preferences, decisionsWritten) = (store, preferences, persistence)
        await decisionsWritten?.value
        await store?.save(preferences)
        await store?.add(examples)
        await store?.record(cleanup)
        await store?.record(choices)
        retrain()
    }

    /// A finished group as a test run records it: as computed, what grouping and ranking saw, suggested and what was kept.
    private func choice(_ group: PhotoGroup) -> Choice? {
        let members = group.photos.compactMap { Grouper.member($0.id, assets: assets, analyses: analyses, styleScores: memo.styleScores) }
        guard members.count == group.photos.count else { return nil }
        let photos = zip(group.photos, members).map { photo, member in
            Choice.Photo(
                photo, member, analysis: analyses[photo.id], suggested: suggestsKeeping(photo.id, in: group), kept: decisions[photo.id]?.keep ?? true)
        }
        return Choice(
            id: group.id, kind: group.kind, grouping: settings.grouping, groupingBias: preferences.groupingBias,
            weights: group.kind.weights(learned: preferences.weights), keepsGood: settings.keepSuggestion == .allGood,
            protectsFavorites: settings.protectFavorites, keepsFun: settings.keepFun, keepsBrackets: settings.keepBrackets, photos: photos)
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
        updateUndoTitles()
    }

    func undo() {
        undoManager.undo()
        updateUndoTitles()
    }

    func redo() {
        undoManager.redo()
        updateUndoTitles()
    }

    private func updateUndoTitles() {
        undoTitle = undoManager.canUndo ? undoManager.undoMenuItemTitle : nil
        redoTitle = undoManager.canRedo ? undoManager.redoMenuItemTitle : nil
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
            let ordered = orderedGroups
            let index = ordered.firstIndex { $0.id == selection } ?? 0
            let neighbor = delta > 0 ? ordered[index...].first(where: isVisible) : ordered[...index].last(where: isVisible)
            select((neighbor ?? visible[0]).id)
        }
    }

    func movePhoto(_ delta: Int) {
        guard let photos = currentGroup?.photos, let index = photos.firstIndex(where: { $0.id == focusedPhoto }) else { return }
        focusedPhoto = photos[min(max(0, index + delta), photos.count - 1)].id
    }

    // MARK: Settings actions

    func resetLearning() {
        trainTask?.cancel()
        (preferences, style, memo.styleScores, styleGroups, agreement) = (Preferences(), nil, [:], 0, (Agreement(), Agreement()))
        let (store, preferences) = (store, preferences)
        Task {
            await store?.save(preferences)
            await store?.forgetExamples()
        }
        regroup()
    }

    /// Refits the weights and the personal style to every finished group, one training at a time.
    private func retrain() {
        let (previous, store) = (trainTask, store)
        previous?.cancel()
        trainTask = Task {
            await previous?.value
            guard let examples = await store?.examples(), !Task.isCancelled else { return }
            let started = ContinuousClock.now
            let (weights, style) = await preferences.fitted(to: examples)
            guard !Task.isCancelled else { return }
            Log.review.info("Learned from \(examples.count) groups, personal style \(style == nil ? "waiting" : "active") (\(started.elapsed))")
            (preferences.weights, self.style, memo.styleScores, styleGroups) = (weights, style, [:], examples.count(where: \.hasChoice))
            agreement = Agreement.recent(examples)
            let preferences = preferences
            await store?.save(preferences)
            regroup()
        }
    }

    func forgetHistory() {
        decisions = [:]
        overrides = [:]
        undoManager.removeAllActions()
        updateUndoTitles()
        let (store, previous) = (store, persistence)
        persistence = Task {
            await previous?.value
            await store?.forgetDecisions()
        }
        regroup()
    }
}

extension AppModel {
    /// A model showing `PreviewSource`'s groups, for SwiftUI previews. Never touches Photos or disk.
    /// `learned` fills in what a few weeks of cleanups would have taught.
    static func preview(staged: Bool = false, empty: Bool = false, learned: Bool = false) -> AppModel {
        let model = AppModel(source: PreviewSource(), settings: AppSettings())
        model.isUpdating = false
        guard !empty else { return model }
        model.assets = Dictionary(uniqueKeysWithValues: PreviewSource.assets.map { ($0.id, $0) })
        model.groups = PreviewSource.groups
        model.sizes = Dictionary(uniqueKeysWithValues: PreviewSource.assets.map { ($0.id, 3_400_000) })
        model.select(PreviewSource.groups.first?.id)
        if staged {
            for photo in PreviewSource.groups[0].photos { model.decisions[photo.id] = Decision(keep: photo.standing == .best, committed: false) }
        }
        if learned {
            model.preferences.learnedGroups = 64
            model.preferences.weights[Signal.eyesOpen.rawValue] = 2.4
            model.preferences.weights[Signal.colorfulness.rawValue] = 0.1
            model.preferences.misfireStrictness = 0.15
            model.style = StyleModel(direction: [], groups: 52)
            (model.styleGroups, model.agreement) = (52, (Agreement(agreed: 41, groups: 50), Agreement(agreed: 30, groups: 50)))
        }
        Task { model.collections = await model.source.collections() }
        return model
    }
}
