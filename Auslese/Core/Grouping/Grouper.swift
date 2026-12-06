//
//  Grouper.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Accelerate
import Foundation

/// Clusters analyzed photos into groups of similar shots.
nonisolated enum Grouper {
    struct Item: Sendable {
        let asset: PhotoAsset
        let print: [Float]
        let faces: Int
        /// `PhotoAnalysis.facePrints`: how the most prominent faces look.
        var people: [[Float]] = []
        /// What the analysis measured, to tell documents, brackets and misfires.
        var signals: QualitySignals?
        var date: Date { asset.creationDate ?? .distantPast }
        var isDocument: Bool { signals?.isDocument == true }
        /// A receipt, a page or a whiteboard: Vision calls it a utility shot, not a memory.
        var isUtility: Bool { signals?.isUtility == true }

        init(asset: PhotoAsset, print: [Float], faces: Int, people: [[Float]] = [], signals: QualitySignals? = nil) {
            (self.asset, self.print, self.faces, self.people, self.signals) = (asset, print, faces, people, signals)
        }

        init(asset: PhotoAsset, analysis: PhotoAnalysis) {
            self.init(
                asset: asset, print: analysis.featurePrint, faces: analysis.signals.faceCount, people: analysis.facePrints, signals: analysis.signals)
        }
    }

    struct Cluster: Sendable {
        let ids: [String]  // oldest first
        let kind: GroupKind
    }

    /// Feature-print distance (L2, normalized prints) and how far apart in time photos may be.
    /// Measured on edited sample images: crops/tilts 0.3–0.55, brightness edits ~0.5, different scenes ≥ 0.67.
    /// shortcut: calibrated on synthetic edits of wallpapers; retune with labeled real groups.
    static func parameters(_ mode: GroupingMode) -> (threshold: Float, window: TimeInterval) {
        switch mode {
        case .strict: (0.35, 60)
        case .balanced: (0.5, 10 * 60)
        case .aggressive: (0.65, 2 * 3600)
        }
    }

    /// Same people in both shots: allow more change (new pose, same moment).
    static let samePeopleAllowance: Float = 0.08
    /// Face prints closer than this show the same person. A face print covers hair and collar, which stay
    /// the same between shots seconds apart and differ between people standing in the same spot.
    /// Between what `Analyzer.facePrintPixel` measured: edited copies of a spot ≤ 0.31, other spots ≥ 0.45.
    /// shortcut: measured on wallpaper spots, as no portraits ship with the system; a new pose moves a face
    /// further than an edit does. Measure on labeled portraits and retune.
    static let samePerson: Float = 0.4
    /// Shots seconds apart are the same moment: a shaky or blurred frame should still join its siblings.
    static let sameMomentAllowance: Float = 0.15
    static let sameMoment: TimeInterval = 2
    /// Closer than this, two photos are the same picture: they link however far apart in time (re-imported,
    /// exported or messaged copies). Measured on wallpapers: half size, JPEG 0.5–0.9 or small color edits
    /// 0.05–0.23, a 3 % crop 0.24–0.31, different shots of one place ≥ 0.6.
    static let nearDuplicate: Float = 0.25
    /// Neighbors compared per photo; keeps dense bursts linear.
    static let maxNeighbors = 40
    /// Screenshots link only with screenshots, only this close and this soon after: at 128 px no text is legible, so two
    /// different chats of one app look alike, and only a near-copy of the same screen may join. Measured on
    /// `MockSource`'s drawn screens (`scripts/measure.sh calibrate`): different screens of one app 0.137 and more
    /// apart (median 0.25, so the photo thresholds joined nearly all of them), shots of one screen 0.008–0.16.
    /// At 0.12 no different screens join and 101 of 121 shots of one screen do; a missed duplicate costs nothing.
    static let screenshotLimit: Float = 0.12
    static let screenshotWindow: TimeInterval = 120
    /// Utility shots (pages, receipts) likewise: at 128 px one page of text looks like the next, and shots of one page
    /// taken a little differently are as far apart as two pages (measured on `MockSource`'s drawn pages: 0.11–0.55 and
    /// 0.13–0.62). So they link only when they say much the same (`textOverlap`, documents only: shots of one page
    /// share a median of all their words, different pages 0.3 at most), or as near-copies, and minutes apart.
    static let documentLimit: Float = 0.12
    static let documentText: Float = 0.6
    /// Fewer words read than this say too little to compare two pages by.
    static let documentWords = 10
    static let documentWindow: TimeInterval = 300
    /// A camera's continuous shooting, without a burst id: this many shots at most this far apart.
    static let seriesCount = 3
    static let seriesGap: TimeInterval = 1
    /// Copies are the same picture at the same instant (a copy keeps its original's capture time), or far apart.
    static let copyGap: TimeInterval = 3600
    /// An exposure bracket: this many shots at most this far apart, each this much brighter or darker than the
    /// others. A camera brackets by a stop or more; drawn shots 0.3 apart in exposure differ by 0.1 and more.
    static let bracketCount = 3
    static let bracketGap: TimeInterval = 2
    static let bracketStep: Float = 0.05

    /// `copies` link however far apart in time (`Copies`).
    static func cluster(_ items: [Item], mode: GroupingMode, bias: Float = 0, copies: Set<Copies.Pair> = []) -> [Cluster] {
        let (threshold, window) = parameters(mode)
        let order = items.indices.sorted { items[$0].date < items[$1].date }
        var parent = Array(items.indices)
        func root(_ i: Int) -> Int {
            var i = i
            while parent[i] != i {
                parent[i] = parent[parent[i]]
                i = parent[i]
            }
            return i
        }
        func union(_ a: Int, _ b: Int) { parent[root(a)] = root(b) }

        var firstOfBurst: [String: Int] = [:]
        for (position, i) in order.enumerated() {
            let a = items[i]
            if let burst = a.asset.burstID {
                if let j = firstOfBurst[burst] { union(i, j) } else { firstOfBurst[burst] = i }
            }
            for j in order[max(0, position - maxNeighbors)..<position].reversed() {
                let b = items[j]
                let gap = a.date.timeIntervalSince(b.date)
                guard gap <= max(window, screenshotWindow, documentWindow) else { break }
                if linked(a, b, gap: gap, threshold: threshold + bias, window: window) { union(i, j) }
            }
        }
        if !copies.isEmpty {
            let index = Dictionary(items.indices.map { (items[$0].asset.id, $0) }, uniquingKeysWith: { first, _ in first })
            for pair in copies {
                // Two screenshots or pages this close may still show different text; a screenshot of a photo finds its original.
                guard let i = index[pair.first], let j = index[pair.second], !(items[i].asset.isScreenshot && items[j].asset.isScreenshot),
                    !(items[i].isUtility || items[j].isUtility) || sameDocument(items[i], items[j])
                else { continue }
                union(i, j)
            }
        }

        var members: [Int: [Int]] = [:]
        for i in order { members[root(i), default: []].append(i) }
        return members.values.filter { $0.count > 1 }.map { group in
            Cluster(ids: group.map { items[$0].asset.id }, kind: kind(of: group.map { items[$0] }))
        }
    }

    /// Whether two photos `gap` seconds apart belong together by time and looks.
    static func linked(_ a: Item, _ b: Item, gap: TimeInterval, threshold: Float, window: TimeInterval) -> Bool {
        if a.asset.isScreenshot || b.asset.isScreenshot {
            return a.asset.isScreenshot && b.asset.isScreenshot && gap <= screenshotWindow && distance(a.print, b.print) < screenshotLimit
        }
        if a.isUtility || b.isUtility { return a.isUtility && b.isUtility && gap <= documentWindow && sameDocument(a, b) }
        guard gap <= window else { return false }
        // Shots of people group by who is in them: A alone, B alone and A with B are three groups,
        // however quickly they were taken in the same spot.
        let people = a.faces > 0 || b.faces > 0
        if people, !samePeople(a, b) { return false }
        var limit = threshold
        if people { limit += samePeopleAllowance }
        if gap <= sameMoment { limit += sameMomentAllowance }
        return distance(a.print, b.print) < limit
    }

    /// As many faces in both, and each face of one with a look-alike of its own in the other, most prominent
    /// first. Without face prints only the count can tell.
    static func samePeople(_ a: Item, _ b: Item) -> Bool {
        guard a.faces == b.faces else { return false }
        guard !a.people.isEmpty, !b.people.isEmpty else { return true }
        var unmatched = b.people
        for face in a.people {
            guard let nearest = unmatched.indices.min(by: { distance(face, unmatched[$0]) < distance(face, unmatched[$1]) }),
                distance(face, unmatched[nearest]) < samePerson
            else { return false }
            unmatched.remove(at: nearest)
        }
        return true
    }

    /// `items` oldest first. The first kind that fits wins: screenshots, documents, a bracket, a series, copies,
    /// near-duplicates, the rest.
    static func kind(of items: [Item]) -> GroupKind {
        if items.allSatisfy(\.asset.isScreenshot) { return .screenshot }
        if items.contains(where: \.asset.isScreenshot) { return .copy }  // a screenshot of a photo, found by `Copies`
        if items.allSatisfy({ $0.signals?.isDocument == true }) { return .document }
        if isBracket(items) { return .bracket }
        if let burst = items[0].asset.burstID, items.allSatisfy({ $0.asset.burstID == burst }) { return .burst }
        if items.count >= seriesCount, zip(items, items.dropFirst()).allSatisfy({ $1.date.timeIntervalSince($0.date) <= seriesGap }) {
            return .burst
        }
        for (n, a) in items.enumerated() {
            for b in items[(n + 1)...] where distance(a.print, b.print) >= nearDuplicate { return .similar }
        }
        let dates = Set(items.map(\.date))
        let span = items[items.count - 1].date.timeIntervalSince(items[0].date)
        return dates.count == 1 || span > copyGap ? .copy : .nearDuplicate
    }

    /// Whether two utility shots show the same page: by their words when both were read, else only as near-copies.
    static func sameDocument(_ a: Item, _ b: Item) -> Bool {
        if let words = a.signals?.words, let others = b.signals?.words, words.count >= documentWords, others.count >= documentWords {
            return textOverlap(words, others) >= documentText
        }
        return distance(a.print, b.print) < documentLimit
    }

    /// Share of words two texts have in common (Jaccard), from sorted distinct hashes.
    static func textOverlap(_ a: [UInt32], _ b: [UInt32]) -> Float {
        var (i, j, shared) = (0, 0, 0)
        while i < a.count, j < b.count {
            if a[i] == b[j] {
                (i, j, shared) = (i + 1, j + 1, shared + 1)
            } else if a[i] < b[j] {
                i += 1
            } else {
                j += 1
            }
        }
        let all = a.count + b.count - shared
        return all == 0 ? 0 : Float(shared) / Float(all)
    }

    /// Shots seconds apart whose brightness steps apart: one picture at several exposures.
    static func isBracket(_ items: [Item]) -> Bool {
        guard items.count >= bracketCount, zip(items, items.dropFirst()).allSatisfy({ $1.date.timeIntervalSince($0.date) <= bracketGap }) else {
            return false
        }
        let levels = items.compactMap(\.signals?.brightness).sorted()
        return levels.count == items.count && zip(levels, levels.dropFirst()).allSatisfy { $1 - $0 >= bracketStep }
    }

    /// Pairs `(i, j)`, `i < j < items.count`, `i < newCount`, whose prints are closer than `limit`, however far
    /// apart in time: the first `newCount` items against all, as matrix products in tiles (for unit prints
    /// |a − b|² = 2 − 2 a·b), looking closer only at rows that come near.
    static func pairs(_ items: [Item], newCount: Int, closerThan limit: Float) -> [(Int, Int)] {
        let dimension = items.first?.print.count ?? 0
        guard dimension > 0, newCount > 0, items.count > 1 else { return [] }
        let tile = 512
        let minimumProduct = 1 - limit * limit / 2 - 0.01  // a little slack; candidates are measured exactly below
        let rows = items.prefix(newCount).flatMap { $0.print.count == dimension ? $0.print : [Float](repeating: 0, count: dimension) }
        var columnTile = [Float](repeating: 0, count: dimension * tile)
        var transposed = columnTile
        var products = [Float](repeating: 0, count: tile * tile)
        var pairs: [(Int, Int)] = []
        for start in stride(from: 0, to: items.count, by: tile) {
            let columns = min(tile, items.count - start)
            for c in 0..<columns where items[start + c].print.count == dimension {
                columnTile.replaceSubrange(c * dimension..<(c + 1) * dimension, with: items[start + c].print)
            }
            vDSP_mtrans(columnTile, 1, &transposed, 1, vDSP_Length(dimension), vDSP_Length(columns))
            for rowStart in stride(from: 0, through: min(start, newCount - 1), by: tile) {
                let count = min(tile, newCount - rowStart)
                rows.withUnsafeBufferPointer { rows in
                    vDSP_mmul(
                        rows.baseAddress! + rowStart * dimension, 1, transposed, 1, &products, 1, vDSP_Length(count), vDSP_Length(columns),
                        vDSP_Length(dimension))
                }
                for r in 0..<count {
                    var best: Float = 0
                    products.withUnsafeBufferPointer { vDSP_maxv($0.baseAddress! + r * columns, 1, &best, vDSP_Length(columns)) }
                    guard best > minimumProduct else { continue }
                    let i = rowStart + r
                    for c in 0..<columns where start + c > i && products[r * columns + c] > minimumProduct {
                        if distance(items[i].print, items[start + c].print) < limit { pairs.append((i, start + c)) }
                    }
                }
            }
        }
        return pairs
    }

    /// Photos already searched for copies, and the copies found. Prints don't change, so each pass
    /// compares only the photos it hasn't seen against all.
    /// shortcut: kept per launch, so the first grouping compares all against all (3.5 s for 50 000 photos on
    /// an M1, plus a second copy of the prints meanwhile); store it with the analyses if launch feels slow.
    struct Copies: Sendable {
        /// Unordered: the smaller id comes first.
        struct Pair: Hashable, Sendable {
            let first, second: String
            init(_ a: String, _ b: String) { (first, second) = a < b ? (a, b) : (b, a) }
        }

        var pairs: Set<Pair> = []
        var checked: Set<String> = []

        mutating func update(with items: [Item]) {
            let fresh = items.filter { !checked.contains($0.asset.id) }
            guard !fresh.isEmpty else { return }
            let ordered = fresh + items.filter { checked.contains($0.asset.id) }
            for (i, j) in Grouper.pairs(ordered, newCount: fresh.count, closerThan: nearDuplicate) {
                pairs.insert(Pair(ordered[i].asset.id, ordered[j].asset.id))
            }
            checked.formUnion(fresh.map(\.asset.id))
        }

        /// A re-analyzed photo is searched again.
        mutating func forget(_ id: String) {
            guard checked.remove(id) != nil else { return }
            pairs = pairs.filter { $0.first != id && $0.second != id }
        }
    }

    static func distance(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count else { return .infinity }
        return sqrt(vDSP.distanceSquared(a, b))
    }
}

nonisolated extension Grouper {
    /// What earlier passes worked out per photo: copies across time, and style scores from the current `StyleModel`.
    struct Memo: Sendable {
        var copies = Copies()
        var styleScores: [String: Float] = [:]
    }

    /// Groups that still contain a photo without a final decision, newest first, each ranked.
    /// Photos `memo` hasn't seen are searched for copies and scored with `style` first; it comes back updated.
    /// With `misfires` (`Preferences.misfireStrictness`), single photos that failed outright come in groups per day.
    @concurrent
    static func rankedGroups(
        assets: [String: PhotoAsset], analyses: [String: PhotoAnalysis], mode: GroupingMode, bias: Double, weights: [Double],
        settled: Set<String>, memo: Memo, style: StyleModel?, misfires strictness: Double? = nil
    ) async -> (groups: [PhotoGroup], memo: Memo) {
        let all = analyses.compactMap { id, analysis in assets[id].map { Item(asset: $0, analysis: analysis) } }
        let misfire = Dictionary(
            uniqueKeysWithValues: strictness.map { strictness in
                all.compactMap { item in item.signals.flatMap { Misfire.reason(item.asset, $0, strictness: strictness) }.map { (item.asset.id, $0) } }
            } ?? [])
        // A blank frame's print says nothing: it would join every other blank frame.
        let items = all.filter { !Misfire.isBlank(misfire[$0.asset.id]) }
        var memo = memo
        Log.signposter.withIntervalSignpost("Copies", "\(items.count - memo.copies.checked.count) new photos") {
            memo.copies.update(with: items)
        }
        let clustered = Log.signposter.withIntervalSignpost("Group", "\(items.count) photos") {
            cluster(items, mode: mode, bias: Float(bias), copies: memo.copies.pairs)
        }
        let grouped = Set(clustered.flatMap(\.ids))
        let clusters = clustered.filter { $0.ids.contains { !settled.contains($0) } }
        let misfires = Misfire.groups(
            all.compactMap { item in
                misfire[item.asset.id].flatMap { grouped.contains(item.asset.id) || settled.contains(item.asset.id) ? nil : (item, $0) }
            })
        var scores = memo.styleScores
        let unscored = clusters.flatMap(\.ids).filter { scores[$0] == nil && analyses[$0] != nil }
        if let style, !unscored.isEmpty {
            Log.signposter.withIntervalSignpost("Style", "\(unscored.count) photos") {
                for (id, score) in zip(unscored, style.scores(unscored.compactMap { analyses[$0]?.featurePrint })) { scores[id] = score }
            }
        }
        let ranking = Log.signposter.beginInterval("Rank", "\(clusters.count) groups")
        defer { Log.signposter.endInterval("Rank", ranking) }
        let groups =
            clusters
            .map { cluster in
                let members = cluster.ids.compactMap { member($0, assets: assets, analyses: analyses, styleScores: scores) }
                return PhotoGroup(
                    id: cluster.ids[0], kind: cluster.kind, date: members.first?.asset.creationDate,
                    photos: Ranker.rank(members, weights: cluster.kind.weights(learned: weights)))
            }
        memo.styleScores = scores
        return ((groups + misfires).sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }, memo)
    }

    /// A photo as the ranker sees it, personal style included.
    static func member(
        _ id: String, assets: [String: PhotoAsset], analyses: [String: PhotoAnalysis], styleScores: [String: Float]
    ) -> (asset: PhotoAsset, signals: QualitySignals)? {
        guard let asset = assets[id], var signals = analyses[id]?.signals else { return nil }
        signals.style = styleScores[id]
        return (asset, signals)
    }
}
