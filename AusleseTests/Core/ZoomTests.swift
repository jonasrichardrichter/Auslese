//
//  ZoomTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreGraphics
import Testing

@testable import Auslese

struct ZoomTests {
    @Test func zoomKeepsTheAnchorInPlace() {
        var zoom = Zoom()
        zoom.zoom(to: 2, around: CGPoint(x: 0.75, y: 0.5))
        // The photo point under the anchor (0.75) stays under it: center + (0.75 - 0.5) / 2 == 0.75.
        #expect(abs(zoom.center.x - 0.625) < 1e-9 && zoom.center.y == 0.5)
        #expect(zoom.offset(in: CGSize(width: 100, height: 100)) == CGSize(width: -25, height: 0))
    }

    @Test func panStopsAtTheEdgesAndZoomStaysInRange() {
        var zoom = Zoom()
        zoom.pan(by: CGSize(width: 50, height: 0), in: CGSize(width: 100, height: 100))
        #expect(zoom.center == CGPoint(x: 0.5, y: 0.5))  // nothing to pan at fit
        zoom.zoom(to: 4)
        zoom.pan(by: CGSize(width: 1000, height: -1000), in: CGSize(width: 100, height: 100))
        #expect(zoom.center == CGPoint(x: 0.125, y: 0.875))  // left/bottom edge of the photo reached
        zoom.zoom(to: 100)
        #expect(zoom.scale == Zoom.range.upperBound)
        zoom.zoom(to: 0.1)
        #expect(!zoom.isZoomed && zoom.center == CGPoint(x: 0.5, y: 0.5))
    }
}
