import Foundation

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
        case .aggressive: "The same scene across a longer stretch of time."
        }
    }
}

extension GroupKind {
    var title: String {
        switch self {
        case .burst: "Burst"
        case .nearDuplicate: "Near-duplicates"
        case .similar: "Similar"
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
        if !reasons.isEmpty { return reasons.joined(separator: " · ") }
        switch standing {
        case .best: return "Close call"
        case .good: return "Nearly as good"
        case .weaker: return "Slightly weaker overall"
        }
    }
}

extension Int64 {
    var fileSize: String { formatted(.byteCount(style: .file)) }
}
