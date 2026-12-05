//
//  MeasurementTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreGraphics
import Testing

@testable import Auslese

struct MeasurementTests {
    private func image(_ draw: (CGContext) -> Void) -> CGImage {
        let context = CGContext(
            data: nil, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        draw(context)
        return context.makeImage()!
    }

    @Test func sharpEdgesScoreHigherThanSoftOnes() throws {
        let sharp = image { c in
            for x in stride(from: 0, to: 256, by: 16) {
                c.setFillColor(gray: x % 32 == 0 ? 1 : 0, alpha: 1)
                c.fill(CGRect(x: x, y: 0, width: 16, height: 256))
            }
        }
        let soft = image { c in
            let gradient = CGGradient(colorSpace: CGColorSpaceCreateDeviceGray(), colorComponents: [0, 1, 1, 1], locations: [0, 1], count: 2)!
            c.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 256, y: 0), options: [])
        }
        #expect(try GrayImage(sharp).sharpness() > GrayImage(soft).sharpness() + 2)
    }

    @Test func clippedFramesExposeWorse() throws {
        let mid = image {
            $0.setFillColor(gray: 0.5, alpha: 1)
            $0.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
        }
        let blown = image {
            $0.setFillColor(gray: 1, alpha: 1)
            $0.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
        }
        #expect(try GrayImage(mid).exposure() > 0.9)
        #expect(try GrayImage(blown).exposure() == 0)
    }

    @Test func eyeOpennessIgnoresHeadTilt() throws {
        let open = [CGPoint(x: 0, y: 0), CGPoint(x: 5, y: 1.5), CGPoint(x: 10, y: 0), CGPoint(x: 5, y: -1.5)]
        let angle = 0.5
        let tilted = open.map { CGPoint(x: $0.x * cos(angle) - $0.y * sin(angle), y: $0.x * sin(angle) + $0.y * cos(angle)) }
        let value = try #require(Analyzer.eyeOpenness(open))
        #expect(abs(value - 0.3) < 0.001)
        #expect(abs(try #require(Analyzer.eyeOpenness(tilted)) - value) < 0.001)
    }
}
