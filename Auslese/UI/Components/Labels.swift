//
//  Labels.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

extension GroupingMode {
    var title: LocalizedStringResource {
        switch self {
        case .strict: .groupingStrictTitle
        case .balanced: .groupingBalancedTitle
        case .aggressive: .groupingAggressiveTitle
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .strict: .groupingStrictDetail
        case .balanced: .groupingBalancedDetail
        case .aggressive: .groupingAggressiveDetail
        }
    }

    var symbol: String {
        switch self {
        case .strict: "square.on.square"
        case .balanced: "square.stack"
        case .aggressive: "square.stack.3d.up"
        }
    }
}

extension AppSettings.KeepSuggestion {
    var title: LocalizedStringResource {
        switch self {
        case .best: .keepSuggestionBestTitle
        case .allGood: .keepSuggestionAllGoodTitle
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .best: .keepSuggestionBestDetail
        case .allGood: .keepSuggestionAllGoodDetail
        }
    }
}

extension AppSettings.RemovalTarget {
    var title: LocalizedStringResource {
        switch self {
        case .recentlyDeleted: .removalRecentlyDeletedTitle
        case .album: .removalAlbumTitle
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .recentlyDeleted: .removalRecentlyDeletedDetail
        case .album: .removalAlbumDetail(album: String(localized: .albumTitle))
        }
    }
}

extension Preferences.Emphasis {
    var title: LocalizedStringResource {
        switch self {
        case .more: .emphasisMore
        case .usual: .emphasisUsual
        case .less: .emphasisLess
        }
    }
}

extension AppSettings.DateRange {
    var title: LocalizedStringResource {
        switch self {
        case .any: .dateRangeAny
        case .month: .dateRangeMonth
        case .year: .dateRangeYear
        case .custom: .dateRangeCustom
        }
    }
}

extension AppSettings.GroupFilter {
    var title: LocalizedStringResource {
        switch self {
        case .all: .groupFilterAll
        case .unreviewed: .groupFilterUnreviewed
        case .closeCalls: .groupFilterCloseCalls
        case .reviewed: .groupFilterReviewed
        }
    }
}

extension AppSettings.GroupSort {
    var title: LocalizedStringResource {
        switch self {
        case .newest: .groupSortNewest
        case .oldest: .groupSortOldest
        case .mostSpace: .groupSortMostSpace
        case .mostPhotos: .groupSortMostPhotos
        }
    }
}

extension GroupKind {
    var title: LocalizedStringResource {
        switch self {
        case .burst: .groupKindBurst
        case .nearDuplicate: .groupKindNearDuplicate
        case .similar: .groupKindSimilar
        case .copy: .groupKindCopy
        case .screenshot: .groupKindScreenshot
        case .document: .groupKindDocument
        case .bracket: .groupKindBracket
        case .misfire: .groupKindMisfire
        }
    }

    var symbol: String {
        switch self {
        case .burst: "square.stack.3d.down.right"
        case .nearDuplicate: "square.on.square"
        case .similar: "clock"
        case .copy: "doc.on.doc"
        case .screenshot: "camera.viewfinder"  // as in Photos
        case .document: "doc.text.viewfinder"
        case .bracket: "plusminus.circle"
        case .misfire: "photo.badge.exclamationmark"
        }
    }
}

extension PhotoGroup {
    /// "Burst · 3 photos", as in the onboarding.
    var summary: LocalizedStringResource { .groupSummary(kind: String(localized: kind.title), photos: photos.count) }
}

extension Reason {
    var text: String {
        switch kind {
        case .strength: String(localized: signal.strength)
        case .weakness: String(localized: signal.weakness)
        case .eyesClosed: String(localized: .reasonEyesClosed)
        case .almostBlack: String(localized: .reasonAlmostBlack)
        case .almostWhite: String(localized: .reasonAlmostWhite)
        case .blurredThroughout: String(localized: .reasonBlurredThroughout)
        }
    }
}

extension Signal {
    var title: LocalizedStringResource {
        switch self {
        case .sharpness: .signalSharpness
        case .faceSharpness: .signalFaceSharpness
        case .faceQuality: .signalFaceQuality
        case .eyesOpen: .signalEyesOpen
        case .exposure: .signalExposure
        case .aesthetics: .signalAesthetics
        case .lensClean: .signalLensClean
        case .resolution: .signalResolution
        case .favorite: .signalFavorite
        case .contrast: .signalContrast
        case .colorfulness: .signalColorfulness
        case .horizon: .signalHorizon
        case .framing: .signalFraming
        case .othersEyesOpen: .signalOthersEyesOpen
        case .othersFaceQuality: .signalOthersFaceQuality
        case .style: .signalStyle
        case .smile: .signalSmile
        case .recency: .signalRecency
        case .document: .signalDocument
        }
    }

    var strength: LocalizedStringResource {
        switch self {
        case .sharpness: .reasonSharper
        case .faceSharpness: .reasonSharperFace
        case .faceQuality: .reasonBetterFace
        case .eyesOpen: .reasonEyesOpen
        case .exposure: .reasonBetterExposure
        case .aesthetics: .reasonBetterComposition
        case .lensClean: .signalLensClean
        case .resolution: .reasonHigherResolution
        case .favorite: .reasonFavorite
        case .contrast: .reasonMoreContrast
        case .colorfulness: .reasonMoreColorful
        case .horizon: .reasonStraighterHorizon
        case .framing: .reasonSubjectWellPlaced
        case .othersEyesOpen: .reasonOthersEyesOpen
        case .othersFaceQuality: .reasonOthersLookBetter
        case .style: .reasonMatchesYourStyle
        case .smile: .reasonMoreSmiles
        case .recency: .reasonNewer
        case .document: .reasonDocumentLarger
        }
    }

    var weakness: LocalizedStringResource {
        switch self {
        case .sharpness: .reasonLessSharp
        case .faceSharpness: .reasonSofterFace
        case .faceQuality: .reasonWeakerFace
        case .eyesOpen: .reasonEyesLessOpen
        case .exposure: .reasonWorseExposure
        case .aesthetics: .reasonWeakerComposition
        case .lensClean: .reasonLensSmudge
        case .resolution: .reasonLowerResolution
        case .favorite: .signalFavorite  // never a weakness: the ranker doesn't name it
        case .contrast: .reasonFlatter
        case .colorfulness: .reasonDullerColors
        case .horizon: .reasonTiltedHorizon
        case .framing: .reasonSubjectLessWellPlaced
        case .othersEyesOpen: .reasonOthersEyesLessOpen
        case .othersFaceQuality: .reasonOthersLookWorse
        case .style: .reasonLessYourStyle
        case .smile: .reasonFewerSmiles
        case .recency: .reasonOlder
        case .document: .reasonDocumentSmaller
        }
    }

    /// One symbol per signal, used by nothing else: the chip shows what a reason is about, its color which way.
    /// Checkmark, trash, star, sparkles and the viewfinder keep their own meanings (keep, delete, best,
    /// learning, screenshots).
    var symbol: String {
        switch self {
        case .sharpness: "dot.viewfinder"
        case .faceSharpness: "person.fill.viewfinder"
        case .faceQuality: "person.crop.square"
        case .eyesOpen: "eye"
        case .exposure: "sun.max"
        case .aesthetics: "photo.artframe"
        case .lensClean: "drop"
        case .resolution: "arrow.up.left.and.arrow.down.right"
        case .favorite: "heart.fill"
        case .contrast: "circle.lefthalf.filled"
        case .colorfulness: "paintpalette"
        case .horizon: "level"
        case .framing: "squareshape.split.3x3"
        case .othersEyesOpen: "eyes"
        case .othersFaceQuality: "person.2"
        case .style: "wand.and.stars"
        case .smile: "face.smiling"
        case .recency: "calendar.badge.clock"
        case .document: "doc.plaintext"
        }
    }
}

extension Reason {
    var symbol: String {
        switch kind {
        case .eyesClosed: "eye.slash"
        case .almostBlack: "sun.min"
        case .almostWhite: "sun.max.trianglebadge.exclamationmark"
        case .strength, .weakness, .blurredThroughout: signal.symbol
        }
    }

    /// Which way it counts, in the colors of Good and Weaker.
    var color: Color { kind == .strength ? Standing.good.color : Standing.weaker.color }
}

extension Standing {
    var symbol: String {
        switch self {
        case .best: "star.fill"
        case .good: "hand.thumbsup.fill"
        case .weaker: "arrow.down.right"
        case .misfire: "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .best: .gold
        case .good: .green
        case .weaker: .orange
        case .misfire: .red
        }
    }
}

extension RankedPhoto {
    var standingTitle: LocalizedStringResource {
        switch standing {
        case .best: .standingBest
        case .good: .standingGood
        case .weaker: .standingWeaker
        case .misfire: .standingMisfire
        }
    }

    /// What VoiceOver reads for a photo: rank, verdict and why,
    /// e.g. "Photo 2 of 4, Good, deleting. Eyes closed and less sharp."
    /// A reason the user's own choices weigh more is explained once more as learned; a fun shot says why it stays.
    func spokenDescription(rank: Int, of count: Int, keep: Bool, learned: Set<Signal> = [], fun: Bool = false) -> String {
        let why = reasons.isEmpty ? String(localized: fallbackReason) : reasons.map(\.text).formatted(.list(type: .and))
        let standing = String(localized: standingTitle)
        let description =
            keep
            ? String(localized: .accessibilityPhotoKeeping(rank: rank, count: count, standing: standing, reasons: why))
            : String(localized: .accessibilityPhotoDeleting(rank: rank, count: count, standing: standing, reasons: why))
        let funHint = fun ? " " + String(localized: .photoFunHelp) : ""
        guard let signal = reasons.first(where: { learned.contains($0.signal) })?.signal else { return description + funHint }
        return description + " " + learnedExplanation(signal) + funHint
    }

    /// "Ranked first because “Open eyes” matters more to you", or for the personal style "… because it looks like the
    /// photos you keep".
    func learnedExplanation(_ signal: Signal) -> String {
        if signal == .style { return String(localized: standing == .best ? .reasonLearnedStyleFirst : .reasonLearnedStyleLower) }
        let title = String(localized: signal.title)
        return String(localized: standing == .best ? .reasonLearnedFirst(signal: title) : .reasonLearnedLower(signal: title))
    }

    var fallbackReason: LocalizedStringResource {
        switch standing {
        case .best: .standingBestFallback
        case .good: .standingGoodFallback
        case .weaker, .misfire: .standingWeakerFallback
        }
    }
}

extension Int64 {
    var fileSize: String { formatted(.byteCount(style: .file)) }
}
