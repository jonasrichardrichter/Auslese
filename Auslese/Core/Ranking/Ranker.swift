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

    var id: Self { self }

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
        case .framing, .style: 0.4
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
        case .style: 0.5
        case .smile: 0.6
        }
    }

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
        }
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

    static func rank(_ members: [(asset: PhotoAsset, signals: QualitySignals)], weights: [Double]) -> [RankedPhoto] {
        guard !members.isEmpty else { return [] }
        let features = features(members)
        let scores = features.map { zip($0, weights).reduce(0) { $0 + $1.0 * $1.1 } }
        let order = members.indices.sorted { scores[$0] != scores[$1] ? scores[$0] > scores[$1] : members[$0].asset.id < members[$1].asset.id }
        let best = order[0]
        let fun = funPick(members, best: best)

        func differences(_ winner: Int, _ loser: Int) -> [Signal] {
            Signal.allCases
                .filter { features[winner][$0.rawValue] - features[loser][$0.rawValue] >= reasonThreshold }
                .sorted {
                    weights[$0.rawValue] * (features[winner][$0.rawValue] - features[loser][$0.rawValue])
                        > weights[$1.rawValue] * (features[winner][$1.rawValue] - features[loser][$1.rawValue])
                }
        }

        return order.enumerated().map { rank, i in
            if rank == 0 {
                let strengths = order.count > 1 ? differences(best, order[1]).prefix(3).map { Reason(signal: $0, kind: .strength) } : []
                return RankedPhoto(id: members[i].asset.id, score: scores[i], standing: .best, reasons: strengths)
            }
            // Not being a favorite isn't a flaw.
            let weaknesses = differences(best, i).filter { $0 != .favorite }.prefix(2).map { signal in
                guard signal == .eyesOpen,
                    let mine = members[i].signals.eyesOpen, let theirs = members[best].signals.eyesOpen,
                    mine < theirs * 0.6
                else { return Reason(signal: signal, kind: .weakness) }
                return Reason(signal: signal, kind: .eyesClosed)
            }
            let standing: Standing = scores[best] - scores[i] < goodGap ? .good : .weaker
            return RankedPhoto(id: members[i].asset.id, score: scores[i], standing: standing, reasons: weaknesses, isFun: i == fun)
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
