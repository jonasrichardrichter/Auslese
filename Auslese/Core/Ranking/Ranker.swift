//
//  Ranker.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation

/// A quality signal the ranker weighs. Order is the index into `Preferences.weights` and stored examples:
/// append new signals at the end, never reorder or remove one (`RankerTests` pins the order).
nonisolated enum Signal: Int, CaseIterable, Identifiable, Sendable {
    case sharpness, faceSharpness, faceQuality, eyesOpen, exposure, aesthetics, lensClean, resolution, favorite
    case contrast, colorfulness, horizon, framing, othersEyesOpen, othersFaceQuality, style, smile
    /// When it was taken: decides between screenshots; for photos it counts only if the user's choices say so.
    case recency
    /// How much of the frame a document fills: decides between shots of a document, never between photos.
    case document

    var id: Self { self }

    /// Signals that say much the same thing. A photo names at most one of each family as a reason,
    /// so "Sharper" never comes with "Sharper face".
    enum Family: Sendable { case focus, eyes, face, expression, light, composition, technical, personal, time }

    var family: Family {
        switch self {
        case .sharpness, .faceSharpness: .focus
        case .eyesOpen, .othersEyesOpen: .eyes
        case .faceQuality, .othersFaceQuality: .face
        case .smile: .expression
        case .exposure, .contrast, .colorfulness: .light
        case .aesthetics, .framing, .horizon, .document: .composition
        case .lensClean, .resolution: .technical
        case .favorite, .style: .personal
        case .recency: .time
        }
    }

    /// A raw difference that clearly matters. Smaller spreads count proportionally less.
    var scale: Double {
        switch self {
        case .sharpness, .faceSharpness, .resolution, .favorite: 1
        case .faceQuality, .othersFaceQuality: 0.2
        case .eyesOpen, .othersEyesOpen: 0.15
        case .exposure: 0.15
        case .aesthetics, .smile: 0.3
        case .lensClean: 0.4
        case .contrast: 0.06
        case .colorfulness: 0.1
        case .horizon: 4  // degrees
        case .framing: 0.4
        case .style: 1  // log-odds: about a 3:1 preference
        case .recency: 60  // seconds
        case .document: 0.1  // of the frame
        }
    }

    /// Starting weight before anything is learned.
    var prior: Double {
        switch self {
        case .sharpness: 1
        case .faceSharpness: 1.2
        case .faceQuality: 1
        case .eyesOpen: 1.5
        case .exposure: 0.6
        case .aesthetics: 0.8
        case .lensClean: 0.5
        case .resolution: 0.4
        case .favorite: 2
        case .contrast: 0.4
        case .colorfulness: 0.3
        case .horizon: 0.5
        case .framing: 0.3
        case .othersEyesOpen: 0.8
        case .othersFaceQuality: 0.5
        case .style: 1  // fixed: `StyleModel` learns how much it matters
        case .smile: 0.6
        case .recency, .document: 0
        }
    }

    /// Whether the user's choices in photo groups move its weight. The style learns through `StyleModel`;
    /// documents are ranked by fixed weights.
    var isLearned: Bool { self != .style && self != .document }

    func value(_ asset: PhotoAsset, _ s: QualitySignals) -> Double? {
        switch self {
        case .sharpness: Double(s.sharpness)
        case .faceSharpness: s.faceSharpness.map(Double.init)
        case .faceQuality: s.faceQuality.map(Double.init)
        case .eyesOpen: s.eyesOpen.map(Double.init)
        case .exposure: Double(s.exposure)
        case .aesthetics: Double(s.aesthetics)
        case .lensClean: Double(s.lensClean)
        case .resolution: log2(Double(max(1, asset.pixelWidth * asset.pixelHeight)))
        case .favorite: asset.isFavorite ? 1 : 0
        case .contrast: Double(s.contrast)
        case .colorfulness: Double(s.colorfulness)
        case .horizon: s.horizonTilt.map { -Double($0) }
        case .framing: s.framing.map(Double.init)
        case .othersEyesOpen: s.othersEyesOpen.map(Double.init)
        case .othersFaceQuality: s.othersFaceQuality.map(Double.init)
        case .style: s.style.map(Double.init)
        case .smile: s.smile.map(Double.init)
        case .recency: asset.creationDate?.timeIntervalSinceReferenceDate
        case .document: s.document.map(Double.init)
        }
    }
}

nonisolated extension GroupKind {
    /// The weights that rank a group of this kind: what was learned for photos; for the rest, what decides there.
    func weights(learned: [Double]) -> [Double] {
        let fixed: [Signal: Double]
        switch self {
        case .burst, .nearDuplicate, .similar: return learned
        // The same picture: the largest file is the original, and among equals the older one.
        case .copy: fixed = [.resolution: 1.5, .sharpness: 0.5, .favorite: 2, .recency: -0.5]
        // The later screenshot of a screen is usually the complete one.
        case .screenshot: fixed = [.recency: 1, .favorite: 2]
        // The shot easiest to read: the page large, sharp and evenly lit, the lens clean.
        case .document: fixed = [.document: 1.5, .sharpness: 1, .exposure: 0.6, .contrast: 0.6, .lensClean: 0.5, .resolution: 0.3, .favorite: 2]
        // The best-exposed shot, if one is to stay.
        case .bracket: fixed = [.exposure: 2, .sharpness: 0.5, .favorite: 2]
        // Not ranked: every photo is judged on its own (`Misfire`).
        case .misfire: fixed = [:]
        }
        return Signal.allCases.map { fixed[$0] ?? 0 }
    }
}

/// Orders the photos of one group and explains the order in words.
nonisolated enum Ranker {
    /// Normalized difference needed before a signal is named as a reason.
    static let reasonThreshold = 0.35
    /// Score gap (in units of fully-differing default-weight signals) below which a photo is still "good".
    static let goodGap = 0.5
    /// An expression this lively (`QualitySignals.expression`) and this far ahead of the best's is a fun shot.
    static let funExpression: Float = 0.5
    static let funLead: Float = 0.25

    /// Features in 0…1 per photo and signal, relative to the rest of the group.
    /// A photo missing a signal others have (e.g. face turned away) gets the minimum.
    static func features(_ members: [(asset: PhotoAsset, signals: QualitySignals)]) -> [[Double]] {
        var features = Array(repeating: Array(repeating: 0.5, count: Signal.allCases.count), count: members.count)
        for signal in Signal.allCases {
            let values = members.map { signal.value($0.asset, $0.signals) }
            // A horizon Vision didn't find says nothing about tilt: unless every photo has one, none wins on it.
            if signal == .horizon, values.contains(where: { $0 == nil }) { continue }
            guard let low = values.compactMap({ $0 }).min(), let high = values.compactMap({ $0 }).max() else { continue }
            let span = max(high - low, signal.scale)
            for (i, value) in values.enumerated() {
                features[i][signal.rawValue] = value.map { ($0 - low) / span } ?? 0
            }
        }
        return features
    }

    /// Reasons a photo names at most: few enough to read at a glance.
    static let maxReasons = 2

    static func rank(_ members: [(asset: PhotoAsset, signals: QualitySignals)], weights: [Double]) -> [RankedPhoto] {
        guard !members.isEmpty else { return [] }
        let features = features(members)
        func score(_ i: Int, without excluded: Signal? = nil) -> Double {
            var total = 0.0
            for signal in Signal.allCases where signal != excluded { total += features[i][signal.rawValue] * weights[signal.rawValue] }
            return total
        }
        func ranked(_ score: (Int) -> Double) -> [Int] {
            let scores = members.indices.map(score)
            return members.indices.sorted { scores[$0] != scores[$1] ? scores[$0] > scores[$1] : members[$0].asset.id < members[$1].asset.id }
        }
        let scores = members.indices.map { score($0) }
        let order = ranked { score($0) }
        let best = order[0]
        let fun = funPick(members, best: best)
        // Without the personal style another photo would be first: the style decided, and says so on both.
        let unstyled = ranked { score($0, without: .style) }[0]
        let displaced = unstyled != best ? unstyled : nil

        func gap(_ winner: Int, _ loser: Int, _ signal: Signal) -> Double { features[winner][signal.rawValue] - features[loser][signal.rawValue] }
        /// Clear differences that counted (a signal learning switched off isn't named), strongest first, one per family.
        func differences(_ winner: Int, _ loser: Int) -> [Signal] {
            var named: Set<Signal.Family> = []
            return Signal.allCases
                .filter { weights[$0.rawValue] > 0 && gap(winner, loser, $0) >= reasonThreshold }
                .sorted { weights[$0.rawValue] * gap(winner, loser, $0) > weights[$1.rawValue] * gap(winner, loser, $1) }
                .filter { named.insert($0.family).inserted }
        }
        func decided(_ signals: [Signal]) -> [Signal] { [.style] + signals.filter { $0.family != .personal } }

        var strengths = order.count > 1 ? differences(best, order[1]) : []
        if displaced != nil { strengths = decided(strengths) }
        strengths = Array(strengths.prefix(maxReasons))
        let shown = Set(strengths.map(\.family))

        return order.enumerated().map { rank, i in
            if rank == 0 {
                return RankedPhoto(
                    id: members[i].asset.id, score: scores[i], standing: .best, reasons: strengths.map { Reason(signal: $0, kind: .strength) })
            }
            // Not being a favorite isn't a flaw, and a laugh isn't fewer smiles.
            var weaknesses = differences(best, i).filter { $0 != .favorite && !(i == fun && $0.family == .expression) }
            // Its own weaknesses first; the mirror of what the best already names only when nothing else is left.
            weaknesses = weaknesses.filter { !shown.contains($0.family) } + weaknesses.filter { shown.contains($0.family) }
            if i == displaced { weaknesses = decided(weaknesses) }
            let reasons = weaknesses.prefix(maxReasons).map { signal in
                guard signal == .eyesOpen,
                    let mine = members[i].signals.eyesOpen, let theirs = members[best].signals.eyesOpen,
                    mine < theirs * 0.6
                else { return Reason(signal: signal, kind: .weakness) }
                return Reason(signal: signal, kind: .eyesClosed)
            }
            let standing: Standing = scores[best] - scores[i] < goodGap ? .good : .weaker
            return RankedPhoto(id: members[i].asset.id, score: scores[i], standing: standing, reasons: reasons, isFun: i == fun)
        }
    }

    /// The liveliest photo after the best, when it is clearly livelier than the best and not clearly blurrier:
    /// a laugh, a face pulled, arms thrown up. Kept next to the best when the user wants that.
    static func funPick(_ members: [(asset: PhotoAsset, signals: QualitySignals)], best: Int) -> Int? {
        let bar = max(funExpression, (members[best].signals.expression ?? 0) + funLead)
        return members.indices
            .filter { i in
                guard i != best, let lively = members[i].signals.expression, lively >= bar else { return false }
                return Double(members[best].signals.sharpness - members[i].signals.sharpness) < Signal.sharpness.scale
            }
            .max { members[$0].signals.expression! < members[$1].signals.expression! }
    }
}
