//
//  Zoom.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreGraphics

/// Zoom and pan shared by the photos in Compare. Kept in each photo's own unit coordinates, so photos
/// of different sizes show the same part of the scene.
nonisolated struct Zoom: Equatable, Sendable {
    static let range: ClosedRange<CGFloat> = 1...8

    /// 1 shows the whole photo.
    private(set) var scale: CGFloat = 1
    /// The point of the photo (0…1 on each axis) at the center of its frame.
    private(set) var center = CGPoint(x: 0.5, y: 0.5)

    var isZoomed: Bool { scale > 1 }

    /// Zooms to `newScale`, keeping the photo point under `anchor` (0…1 in the frame) in place.
    mutating func zoom(to newScale: CGFloat, around anchor: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
        let point = CGPoint(x: center.x + (anchor.x - 0.5) / scale, y: center.y + (anchor.y - 0.5) / scale)
        scale = min(max(newScale, Self.range.lowerBound), Self.range.upperBound)
        center = CGPoint(x: point.x - (anchor.x - 0.5) / scale, y: point.y - (anchor.y - 0.5) / scale)
        clamp()
    }

    /// Follows a drag of `translation` points across a frame of `size`.
    mutating func pan(by translation: CGSize, in size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        center.x -= translation.width / (size.width * scale)
        center.y -= translation.height / (size.height * scale)
        clamp()
    }

    /// Where the photo, scaled by `scale` around its middle, moves inside a frame of `size`.
    func offset(in size: CGSize) -> CGSize {
        CGSize(width: (0.5 - center.x) * size.width * scale, height: (0.5 - center.y) * size.height * scale)
    }

    /// The photo always covers its frame: no empty margins while zoomed.
    private mutating func clamp() {
        let half = 0.5 / scale
        center = CGPoint(x: min(max(center.x, half), 1 - half), y: min(max(center.y, half), 1 - half))
    }
}
