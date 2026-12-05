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
        var date: Date { asset.creationDate ?? .distantPast }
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

    /// Same number of people in both shots: allow more change (new pose, same moment).
    static let samePeopleAllowance: Float = 0.08
    /// Shots seconds apart are the same moment: a shaky or blurred frame should still join its siblings.
    static let sameMomentAllowance: Float = 0.15
    static let sameMoment: TimeInterval = 2
    static let nearDuplicate: Float = 0.25
    /// Neighbors compared per photo; keeps dense bursts linear.
    static let maxNeighbors = 40

    static func cluster(_ items: [Item], mode: GroupingMode, bias: Float = 0) -> [Cluster] {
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
                guard gap <= window else { break }
                var limit = threshold + bias
                if a.faces > 0, a.faces == b.faces { limit += samePeopleAllowance }
                if gap <= sameMoment { limit += sameMomentAllowance }
                if distance(a.print, b.print) < limit { union(i, j) }
            }
        }

        var members: [Int: [Int]] = [:]
        for i in order { members[root(i), default: []].append(i) }
        return members.values.filter { $0.count > 1 }.map { group in
            Cluster(ids: group.map { items[$0].asset.id }, kind: kind(of: group.map { items[$0] }))
        }
    }

    static func kind(of items: [Item]) -> GroupKind {
        if let burst = items[0].asset.burstID, items.allSatisfy({ $0.asset.burstID == burst }) { return .burst }
        for (n, a) in items.enumerated() {
            for b in items[(n + 1)...] where distance(a.print, b.print) >= nearDuplicate { return .similar }
        }
        return .nearDuplicate
    }

    static func distance(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count else { return .infinity }
        return sqrt(vDSP.distanceSquared(a, b))
    }
}
