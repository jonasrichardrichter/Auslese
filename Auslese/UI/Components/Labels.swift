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
    var title: String {
        switch self {
        case .strict: "Strict"
        case .balanced: "Balanced"
        case .aggressive: "Aggressive"
        }
    }

    var detail: String {
        switch self {
        case .strict: "Near-duplicates and bursts only."
        case .balanced: "Similar shots of the same moment."
        case .aggressive: "The same scene over a longer time."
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
    var title: String {
        switch self {
        case .best: "Only the best photo"
        case .allGood: "Every photo ranked Good"
        }
    }

    var detail: String {
        switch self {
        case .best: "Everything else in a group starts out as Delete."
        case .allGood: "Close calls stay; only clearly weaker shots start out as Delete."
        }
    }
}

extension Priority {
    var title: String {
        switch self {
        case .less: "Less"
        case .normal: "Normal"
        case .more: "More"
        }
    }
}

extension AppModel.DateRange {
    var title: String {
        switch self {
        case .any: "Any Time"
        case .month: "Last 30 Days"
        case .year: "Last 12 Months"
        case .custom: "Custom"
        }
    }
}

extension GroupKind {
    var title: String {
        switch self {
        case .burst: "Burst"
        case .nearDuplicate: "Same shot"
        case .similar: "Same moment"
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
    var summary: String { "\(kind.title) · \(photos.count) photos" }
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
    var standingTitle: String {
        switch standing {
        case .best: "Best"
        case .good: "Good"
        case .weaker: "Weaker"
        }
    }

    var explanation: String {
        reasons.isEmpty ? fallbackReason : reasons.map(\.text).joined(separator: " · ")
    }

    /// What VoiceOver reads for a photo: rank, verdict and why,
    /// e.g. "Photo 2 of 4, Good, deleting. Eyes closed and less sharp."
    func spokenDescription(rank: Int, of count: Int, keep: Bool) -> String {
        let why = reasons.isEmpty ? fallbackReason : reasons.map(\.text).formatted(.list(type: .and))
        return keep
            ? String(localized: "Photo \(rank) of \(count), \(standingTitle), keeping. \(why)")
            : String(localized: "Photo \(rank) of \(count), \(standingTitle), deleting. \(why)")
    }

    var fallbackReason: String {
        switch standing {
        case .best: "Close call"
        case .good: "Nearly as good"
        case .weaker: "Slightly weaker overall"
        }
    }
}

extension Int64 {
    var fileSize: String { formatted(.byteCount(style: .file)) }
}
