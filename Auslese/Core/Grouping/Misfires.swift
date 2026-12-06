//
//  Misfires.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 06.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation

/// Photos that failed outright, judged on their own rather than against siblings: a frame nearly black or nearly
/// white with nothing in it (a pocket shot, a covered or blown-out lens), or a single shot blurred throughout.
/// Collected per day into groups of their own (`GroupKind.misfire`) that suggest deleting every photo.
///
/// Never a favorite, an edited photo, a screenshot, a document or a photo with a face: those were wanted. The
/// limits are hard on purpose, and every suggestion the user keeps makes them stricter (`Preferences.learn(misfires:)`).
/// shortcut: limits measured on `MockSource`'s drawn misfires (`scripts/measure.sh calibrate`); measure on labeled
/// real misfires and retune.
nonisolated enum Misfire {
    /// Mean luminance below (above) which a frame is nearly black (white)…
    static let darkLimit: Float = 0.08
    static let brightLimit: Float = 0.92
    /// …when it also has almost no contrast: nothing in it. A night sky with lights or a snowy slope has more.
    static let flatLimit: Float = 0.04
    /// Sharpness (log Laplacian variance) below which a frame Vision also finds this unappealing is blurred throughout.
    /// Measured on `MockSource`: drawn frames blurred throughout score 0.98–1.95 and -0.98…-0.82; every other drawn
    /// photo, shaken ones included, -0.65 and above.
    static let blurLimit: Float = 2
    static let appealLimit: Float = -0.7

    /// Why a photo is a misfire, or `nil`. `strictness`, 0…1, narrows every limit; at 1 nothing is one.
    static func reason(_ asset: PhotoAsset, _ s: QualitySignals, strictness: Double) -> Reason.Kind? {
        guard !asset.isFavorite, !asset.isEdited, !asset.isScreenshot, s.faceCount == 0, !s.isUtility else { return nil }
        let room = Float(1 - min(1, max(0, strictness)))
        if s.contrast < flatLimit * room {
            if s.brightness < darkLimit * room { return .almostBlack }
            if s.brightness > 1 - (1 - brightLimit) * room { return .almostWhite }
        }
        return s.sharpness < blurLimit * room && s.aesthetics < appealLimit ? .blurredThroughout : nil
    }

    /// A blank frame: nearly black or white. Its feature print says nothing, so it must not join a group.
    static func isBlank(_ kind: Reason.Kind?) -> Bool { kind == .almostBlack || kind == .almostWhite }

    /// One group per day, oldest photo first; groups newest first are sorted by the caller.
    static func groups(_ misfires: [(item: Grouper.Item, reason: Reason.Kind)], calendar: Calendar = .current) -> [PhotoGroup] {
        Dictionary(grouping: misfires) { calendar.startOfDay(for: $0.item.date) }.values.map { day in
            let photos = day.sorted { ($0.item.date, $0.item.asset.id) < ($1.item.date, $1.item.asset.id) }
            return PhotoGroup(
                id: photos[0].item.asset.id, kind: .misfire, date: photos[0].item.asset.creationDate,
                photos: photos.map { photo in
                    RankedPhoto(
                        id: photo.item.asset.id, score: 0, standing: .misfire,
                        reasons: [Reason(signal: photo.reason == .blurredThroughout ? .sharpness : .exposure, kind: photo.reason)])
                })
        }
    }
}
