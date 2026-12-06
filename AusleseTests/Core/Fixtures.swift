//
//  Fixtures.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation

@testable import Auslese

func asset(
    _ id: String, at seconds: TimeInterval, burst: String? = nil, pixels: Int = 4000, favorite: Bool = false, screenshot: Bool = false,
    edited: Bool = false
) -> PhotoAsset {
    PhotoAsset(
        id: id, creationDate: Date(timeIntervalSinceReferenceDate: seconds), modificationDate: nil,
        pixelWidth: pixels, pixelHeight: pixels * 3 / 4, burstID: burst, isFavorite: favorite, isScreenshot: screenshot, isEdited: edited)
}

/// Unit vector pointing mostly along `axis`, tilted by `tilt` toward the next axis.
func featurePrint(_ axis: Int, tilt: Float = 0) -> [Float] {
    var v = [Float](repeating: 0, count: 8)
    v[axis] = cos(tilt)
    v[(axis + 1) % 8] = sin(tilt)
    return v
}

func signals(
    sharpness: Float = 5, faceSharpness: Float? = nil, eyes: Float? = nil, faces: Int = 0, aesthetics: Float = 0.2, brightness: Float = 0.5,
    contrast: Float = 0.2, utility: Bool = false, document: Float? = nil
) -> QualitySignals {
    QualitySignals(
        sharpness: sharpness, exposure: 0.8, aesthetics: aesthetics, lensClean: 1, faceCount: faces,
        faceQuality: faces > 0 ? 0.5 : nil, faceSharpness: faceSharpness, eyesOpen: eyes,
        othersEyesOpen: faces > 1 ? eyes : nil, othersFaceQuality: faces > 1 ? 0.5 : nil,
        contrast: contrast, colorfulness: 0.15, horizonTilt: nil, framing: 0.5, brightness: brightness, isUtility: utility, document: document)
}
