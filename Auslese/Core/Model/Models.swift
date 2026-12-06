//
//  Models.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation

/// A photo as its source describes it, before any pixels are loaded.
nonisolated struct PhotoAsset: Sendable, Hashable, Identifiable, Codable {
    let id: String
    let creationDate: Date?
    let modificationDate: Date?
    let pixelWidth: Int
    let pixelHeight: Int
    let burstID: String?
    let isFavorite: Bool
    /// A screenshot: grouped only with screenshots, and kept by date rather than by looks.
    var isScreenshot = false
    /// Edited in Photos: someone cared about it, so it is never suggested as a misfire.
    var isEdited = false

    /// Changes whenever the photo is edited, so cached analysis can be invalidated.
    var version: Double { modificationDate?.timeIntervalSinceReferenceDate ?? 0 }
}

/// Where the full-quality version of a photo is right now.
nonisolated enum Availability: Sendable, Equatable {
    case local
    case iCloud
    case downloading(Double)
    case failed
}

/// On-device measurements for one version of a photo.
nonisolated struct PhotoAnalysis: Sendable {
    var featurePrint: [Float]  // L2-normalized scene embedding
    /// How the most prominent faces look (`Analyzer.facePrints`), most prominent first: tells who is in the shot.
    var facePrints: [[Float]] = []
    var signals: QualitySignals
}

/// "Main person" is the most prominent face: the largest, discounted by its distance from the middle.
/// Everyone else counts separately, so learning can tell how much the others matter.
nonisolated struct QualitySignals: Sendable, Codable {
    var sharpness: Float  // log Laplacian variance of the whole frame
    var exposure: Float  // 0…1, penalizes clipping and extreme brightness
    var aesthetics: Float  // Vision overall score, -1…1
    var lensClean: Float  // 1 - Vision smudge confidence
    var faceCount: Int
    var faceQuality: Float?  // Vision face capture quality of the main person
    var faceSharpness: Float?  // log Laplacian variance of the main person's face
    var eyesOpen: Float?  // eye aspect ratio of the main person
    var othersEyesOpen: Float?  // smallest eye aspect ratio among everyone else
    var othersFaceQuality: Float?  // mean face capture quality of everyone else
    var contrast: Float  // RMS contrast of the luminance, 0…0.5
    var colorfulness: Float  // Hasler–Süsstrunk colorfulness, 0 for gray
    var horizonTilt: Float?  // degrees off level, when Vision finds a horizon
    var framing: Float?  // 0…1, how close the subject sits to a thirds or golden-section crossing
    var smile: Float?  // 0…1, mean over all faces (`Analyzer.mouth`)
    var expression: Float?  // 0…1, the liveliest face or body: mouth wide open, head tilted far, arms up
    var brightness: Float = 0.5  // mean luminance, 0…1
    var isUtility = false  // Vision: a receipt, document, whiteboard or the like rather than a memory
    var document: Float?  // share of the frame a document Vision finds covers, 0…1
    var words: [UInt32]?  // on a document: hashes of the distinct words Vision reads (`Analyzer.words`), never the text
    var style: Float?  // log-odds from `StyleModel`, filled in at ranking time, never cached
}

nonisolated enum GroupingMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case strict, balanced, aggressive
    var id: Self { self }
}

/// What a group is. It says how the group was found and what decides within it (`GroupKind.weights`):
/// photos of one moment by how they look, copies by which file is the original, screenshots by date.
nonisolated enum GroupKind: String, CaseIterable, Codable, Sendable {
    /// Shots in quick succession: a burst, or a camera's continuous shooting.
    case burst
    /// Taken twice: the same picture, seconds apart.
    case nearDuplicate
    /// The same moment from a slightly different angle, or the same scene a while later.
    case similar
    /// The same picture as another file: re-imported, exported or sent back by a messenger.
    case copy
    /// Screenshots of the same screen.
    case screenshot
    /// Shots of a document, a receipt or a whiteboard: the one easiest to read wins.
    case document
    /// One picture at several exposures, seconds apart, often to be merged later.
    case bracket
    /// Single photos of one day that failed outright: pocket shots, blown-out or blurred frames (`Misfire`).
    case misfire

    /// Whether choices here teach the ranking. Keeping a copy, a screenshot or a document says nothing about taste
    /// in photos; misfires teach only how strict to be about them.
    var teaches: Bool {
        switch self {
        case .burst, .nearDuplicate, .similar: true
        case .copy, .screenshot, .document, .bracket, .misfire: false
        }
    }
}

nonisolated extension QualitySignals {
    /// A document Vision finds that fills a fair part of a frame it also calls a utility shot, not a memory.
    var isDocument: Bool { isUtility && (document ?? 0) >= 0.2 }
}

/// Where a photo stands in its group; a misfire is judged on its own.
nonisolated enum Standing: String, Codable, Sendable { case best, good, weaker, misfire }

nonisolated struct RankedPhoto: Sendable, Identifiable {
    let id: String
    let score: Double
    let standing: Standing
    /// Best photo: strengths over the runner-up. Others: weaknesses against the best.
    let reasons: [Reason]
    /// Not the best, but clearly livelier: worth keeping next to it (`Ranker.funPick`).
    var isFun = false
}

/// Why a photo ranks where it does; `Labels.swift` words it.
nonisolated struct Reason: Sendable, Hashable {
    /// A misfire's reasons are absolute: what is wrong with the photo itself.
    enum Kind: Sendable, Hashable { case strength, weakness, eyesClosed, almostBlack, almostWhite, blurredThroughout }
    let signal: Signal
    let kind: Kind
}

nonisolated struct PhotoGroup: Sendable, Identifiable {
    let id: String
    let kind: GroupKind
    let date: Date?
    let photos: [RankedPhoto]  // best first

    /// The runner-up is nearly as good as the best: the suggestion is unsure and worth a look.
    var isCloseCall: Bool { photos.count > 1 && photos[1].standing == .good }
}

nonisolated struct Decision: Sendable, Equatable {
    var keep: Bool
    var committed: Bool
}

/// One confirmed cleanup: what the celebration shows, and kept for statistics.
nonisolated struct Cleanup: Sendable, Equatable {
    var date = Date.now
    let deleted: Int
    let bytes: Int64
    let groups: Int
    let kept: Int
    /// Finished groups where the user kept exactly what Auslese suggested.
    var agreed = 0
    /// Went to the review album instead of Recently Deleted.
    var toAlbum = false
}

nonisolated struct ScanScope: Sendable, Equatable {
    var collectionID: String?
    var start: Date?
    var end: Date?
}

nonisolated struct PhotoCollection: Sendable, Identifiable, Hashable {
    let id: String
    let title: String
    let isSmart: Bool
    let count: Int
    let symbol: String  // SF Symbol, available on macOS and iOS
}
