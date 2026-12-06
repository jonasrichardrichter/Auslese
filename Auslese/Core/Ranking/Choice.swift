//
//  Choice.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 06.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation

/// One group finished in a test run: everything the ranking saw, what Auslese suggested and what the user kept,
/// so the ranking can be improved offline. No identifiers, places or capture dates.
nonisolated struct Choice: Codable, Sendable {
    struct Photo: Codable, Sendable {
        /// Personal style included, as it was ranked.
        var signals: QualitySignals
        /// The feature print as raw `Float`s.
        var print: Data
        var favorite, edited, screenshot, burst: Bool
        var width, height: Int
        /// Taken this long after the group's first shot.
        var seconds: Double?
        var score: Double
        var standing: Standing
        var fun: Bool
        var suggested, kept: Bool

        var featurePrint: [Float] { print.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) } }
    }

    var date = Date.now
    var kind: GroupKind
    /// The weights the group was ranked with (`GroupKind.weights`).
    var weights: [Double]
    /// What decides the suggestion besides the ranking (`AppModel.suggestsKeeping`).
    var keepsGood, protectsFavorites, keepsFun, keepsBrackets: Bool
    /// In the order shown, best first.
    var photos: [Photo]

    /// The photos as the ranker sees them, named by their place in the group.
    var members: [(asset: PhotoAsset, signals: QualitySignals)] {
        photos.enumerated().map { index, photo in
            let asset = PhotoAsset(
                id: String(index), creationDate: photo.seconds.map(Date.init(timeIntervalSinceReferenceDate:)), modificationDate: nil,
                pixelWidth: photo.width, pixelHeight: photo.height, burstID: photo.burst ? "burst" : nil, isFavorite: photo.favorite,
                isScreenshot: photo.screenshot, isEdited: photo.edited)
            return (asset, photo.signals)
        }
    }
}

nonisolated extension Choice.Photo {
    /// `photo` as ranked from `member`; `start` is when the group's first shot was taken.
    init(
        _ photo: RankedPhoto, _ member: (asset: PhotoAsset, signals: QualitySignals), print: [Float], start: Date?, suggested: Bool, kept: Bool
    ) {
        let asset = member.asset
        self.init(
            signals: member.signals, print: print.withUnsafeBufferPointer { Data(buffer: $0) }, favorite: asset.isFavorite,
            edited: asset.isEdited, screenshot: asset.isScreenshot, burst: asset.burstID != nil, width: asset.pixelWidth,
            height: asset.pixelHeight, seconds: start.flatMap { asset.creationDate?.timeIntervalSince($0) }, score: photo.score,
            standing: photo.standing, fun: photo.isFun, suggested: suggested, kept: kept)
    }
}
