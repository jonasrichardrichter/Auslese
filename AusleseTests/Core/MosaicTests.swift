//
//  MosaicTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreGraphics
import Testing

@testable import Auslese

struct MosaicTests {
    @Test func singlePhotoFillsTheBox() {
        let frames = Mosaic.frames(aspects: [1.5], in: CGSize(width: 1000, height: 600), spacing: 10, caption: 0, minRowHeight: 100)
        #expect(frames == [CGRect(x: 50, y: 0, width: 900, height: 600)])
    }

    @Test func wideBoxUsesOneRowTallBoxStacks() {
        let wide = Mosaic.frames(aspects: [1.5, 1.5], in: CGSize(width: 1000, height: 300), spacing: 10, caption: 0, minRowHeight: 50)
        #expect(wide[0].minY == wide[1].minY && wide[0].height == 300)
        let tall = Mosaic.frames(aspects: [1.5, 1.5], in: CGSize(width: 400, height: 1000), spacing: 10, caption: 0, minRowHeight: 50)
        #expect(tall[0].minY < tall[1].minY && abs(tall[0].width - 400) < 0.001)
    }

    @Test func keepsAspectRatiosStaysInBoundsAndNeverOverlaps() {
        let aspects: [CGFloat] = [1.5, 0.75, 1.33, 1, 0.56, 2.4, 1.5]
        let size = CGSize(width: 900, height: 600)
        let frames = Mosaic.frames(aspects: aspects, in: size, spacing: 12, caption: 30, minRowHeight: 60)
        for (frame, aspect) in zip(frames, aspects) {
            #expect(abs(frame.width / (frame.height - 30) - aspect) < 0.001)
            #expect(CGRect(origin: .zero, size: size).insetBy(dx: -0.001, dy: -0.001).contains(frame))
        }
        for i in frames.indices { for j in frames.indices where i < j { #expect(!frames[i].insetBy(dx: 0.5, dy: 0.5).intersects(frames[j])) } }
    }

    @Test func largeGroupsScrollInsteadOfShrinking() {
        let frames = Mosaic.frames(
            aspects: Array(repeating: 1.5, count: 40), in: CGSize(width: 800, height: 500), spacing: 10, caption: 30, minRowHeight: 150)
        #expect(frames.allSatisfy { $0.height - 30 >= 150 - 0.001 })
        #expect((frames.map(\.maxY).max() ?? 0) > 500)
    }

    @Test func manyPhotosInANarrowBoxStayInsideItsWidth() {
        // 40 photos: the gaps of a single row (39 × 20) are wider than the box.
        let frames = Mosaic.frames(
            aspects: Array(repeating: 4 / 3, count: 40), in: CGSize(width: 592, height: 420), spacing: 20, caption: 34, minRowHeight: 120)
        #expect(frames.allSatisfy { $0.minX >= 0 && $0.maxX <= 592.001 && $0.height - 34 >= 120 - 0.001 })
        #expect((frames.map(\.maxY).max() ?? 0) > 420)
    }

    @Test func photosAreComparedAtSimilarSizes() {
        // Three 4:3 shots in a landscape area: one even row beats a 2 + 1 layout with one oversized photo.
        let frames = Mosaic.frames(aspects: [4 / 3, 4 / 3, 4 / 3], in: CGSize(width: 912, height: 560), spacing: 20, caption: 34, minRowHeight: 160)
        #expect(Set(frames.map(\.minY)).count == 1)
        #expect(Set(frames.map { Int($0.height.rounded()) }).count == 1)
        #expect(frames[0].minY > 0)  // centered vertically, not scrolled
    }

    @Test func compareCanBeForcedIntoOneRow() {
        let frames = Mosaic.frames(
            aspects: [1.5, 1.5], in: CGSize(width: 400, height: 1000), spacing: 10, caption: 0, minRowHeight: 0, rowCounts: 1...1)
        #expect(frames[0].minY == frames[1].minY)
    }
}
