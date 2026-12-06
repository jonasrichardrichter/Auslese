//
//  Choice.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 06.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation

/// One group finished in a test run, kept as Auslese computed it: every photo with its identifier, everything grouping
/// and ranking saw, what Auslese suggested and what the user kept, so both can be tuned offline. Stays on the Mac.
nonisolated struct Choice: Codable, Sendable {
    struct Photo: Codable, Sendable {
        var asset: PhotoAsset
        /// Personal style included, as it was ranked.
        var signals: QualitySignals
        /// The feature print and the face prints (`PhotoAnalysis`), each as raw `Float`s.
        var print: Data
        var faces: [Data]
        var score: Double
        var standing: Standing
        var fun: Bool
        var suggested, kept: Bool

        var featurePrint: [Float] { print.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) } }
    }

    var date = Date.now
    var analyzer = Analyzer.version
    /// The group's identifier (`PhotoGroup.id`).
    var id: String
    var kind: GroupKind
    var grouping: GroupingMode
    var groupingBias: Double
    /// The weights the group was ranked with (`GroupKind.weights`).
    var weights: [Double]
    /// What decides the suggestion besides the ranking (`AppModel.suggestsKeeping`).
    var keepsGood, protectsFavorites, keepsFun, keepsBrackets: Bool
    /// In the order shown, best first.
    var photos: [Photo]

    /// The photos as the ranker sees them.
    var members: [(asset: PhotoAsset, signals: QualitySignals)] { photos.map { ($0.asset, $0.signals) } }
}

nonisolated extension Choice.Photo {
    /// `photo` as ranked from `member` and `analysis`.
    init(_ photo: RankedPhoto, _ member: (asset: PhotoAsset, signals: QualitySignals), analysis: PhotoAnalysis?, suggested: Bool, kept: Bool) {
        func raw(_ floats: [Float]) -> Data { floats.withUnsafeBufferPointer { Data(buffer: $0) } }
        self.init(
            asset: member.asset, signals: member.signals, print: raw(analysis?.featurePrint ?? []), faces: (analysis?.facePrints ?? []).map(raw),
            score: photo.score, standing: photo.standing, fun: photo.isFun, suggested: suggested, kept: kept)
    }
}
