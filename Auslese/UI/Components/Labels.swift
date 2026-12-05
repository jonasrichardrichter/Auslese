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

extension AppModel.KeepSuggestion {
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

extension AppModel.RemovalTarget {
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

extension Priority {
    var title: LocalizedStringResource {
        switch self {
        case .less: .priorityLess
        case .normal: .priorityNormal
        case .more: .priorityMore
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

extension AppModel.DateRange {
    var title: LocalizedStringResource {
        switch self {
        case .any: .dateRangeAny
        case .month: .dateRangeMonth
        case .year: .dateRangeYear
        case .custom: .dateRangeCustom
        }
    }
}

extension AppModel.GroupFilter {
    var title: LocalizedStringResource {
        switch self {
        case .all: .groupFilterAll
        case .unreviewed: .groupFilterUnreviewed
        case .closeCalls: .groupFilterCloseCalls
        }
    }
}

extension GroupKind {
    var title: LocalizedStringResource {
        switch self {
        case .burst: .groupKindBurst
        case .nearDuplicate: .groupKindNearDuplicate
        case .similar: .groupKindSimilar
        }
    }

    var symbol: String {
        switch self {
        case .burst: "square.stack.3d.down.right"
        case .nearDuplicate: "square.on.square"
        case .similar: "clock"
        }
    }
}

extension PhotoGroup {
    /// "Burst · 3 photos", as in the onboarding.
    var summary: LocalizedStringResource { .groupSummary(kind: String(localized: kind.title), photos: photos.count) }
}

extension Signal {
    var symbol: String {
        switch self {
        case .sharpness: "camera.aperture"
        case .faceSharpness: "person.crop.square"
        case .faceQuality: "face.smiling"
        case .eyesOpen: "eye"
        case .exposure: "sun.max"
        case .aesthetics: "camera.viewfinder"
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
        }
    }
}

extension Standing {
    var symbol: String {
        switch self {
        case .best: "star.fill"
        case .good: "hand.thumbsup.fill"
        case .weaker: "arrow.down.right"
        }
    }

    var color: Color {
        switch self {
        case .best: .gold
        case .good: .green
        case .weaker: .orange
        }
    }
}

extension RankedPhoto {
    var standingTitle: LocalizedStringResource {
        switch standing {
        case .best: .standingBest
        case .good: .standingGood
        case .weaker: .standingWeaker
        }
    }

    /// What VoiceOver reads for a photo: rank, verdict and why,
    /// e.g. "Photo 2 of 4, Good, deleting. Eyes closed and less sharp."
    /// A reason the user's own choices weigh more is explained once more as learned.
    func spokenDescription(rank: Int, of count: Int, keep: Bool, learned: Set<Signal> = []) -> String {
        let why = reasons.isEmpty ? String(localized: fallbackReason) : reasons.map(\.text).formatted(.list(type: .and))
        let standing = String(localized: standingTitle)
        let description =
            keep
            ? String(localized: .accessibilityPhotoKeeping(rank: rank, count: count, standing: standing, reasons: why))
            : String(localized: .accessibilityPhotoDeleting(rank: rank, count: count, standing: standing, reasons: why))
        guard let signal = reasons.first(where: { learned.contains($0.signal) })?.signal else { return description }
        return description + " " + learnedExplanation(signal)
    }

    /// "Ranked first because “Eyes open” matters more to you".
    func learnedExplanation(_ signal: Signal) -> String {
        let title = String(localized: signal.title)
        return String(localized: standing == .best ? .reasonLearnedFirst(signal: title) : .reasonLearnedLower(signal: title))
    }

    var fallbackReason: LocalizedStringResource {
        switch standing {
        case .best: .standingBestFallback
        case .good: .standingGoodFallback
        case .weaker: .standingWeakerFallback
        }
    }
}

extension Int64 {
    var fileSize: String { formatted(.byteCount(style: .file)) }
}
