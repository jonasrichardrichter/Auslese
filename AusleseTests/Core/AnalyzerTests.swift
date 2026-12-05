//
//  AnalyzerTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreImage
import Foundation
import Testing

@testable import Auslese

struct AnalyzerTests {
    private let wallpapers = "/System/Library/Desktop Pictures/.thumbnails/"

    private func load(_ name: String, _ edit: (CIImage) -> CIImage = { $0 }) throws -> CGImage {
        let image = try #require(CIImage(contentsOf: URL(fileURLWithPath: wallpapers + name)))
        let edited = edit(image)
        return try #require(CIContext().createCGImage(edited, from: edited.extent))
    }

    @Test func editedCopiesStayCloseAndBlurIsNoticed() async throws {
        let original = try await Analyzer.analyze(load("Big Sur Road.heic"))
        let cropped = try await Analyzer.analyze(
            load("Big Sur Road.heic") { $0.cropped(to: $0.extent.insetBy(dx: $0.extent.width * 0.075, dy: $0.extent.height * 0.075)) })
        let blurred = try await Analyzer.analyze(load("Big Sur Road.heic") { $0.applyingGaussianBlur(sigma: 2).cropped(to: $0.extent) })
        let other = try await Analyzer.analyze(load("Catalina Rock.heic"))

        let balanced = Grouper.parameters(.balanced).threshold
        #expect(Grouper.distance(original.featurePrint, cropped.featurePrint) < balanced)
        #expect(Grouper.distance(original.featurePrint, other.featurePrint) > Grouper.parameters(.aggressive).threshold)
        #expect(blurred.signals.sharpness < original.signals.sharpness - 0.5)
        #expect(original.signals.faceCount == 0 && original.signals.eyesOpen == nil)
    }

    @Test func contrastColorAndHorizonFollowEdits() async throws {
        let original = try await Analyzer.analyze(load("Big Sur Road.heic"))
        let flat = try await Analyzer.analyze(
            load("Big Sur Road.heic") { $0.applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 0.4]) })
        let gray = try await Analyzer.analyze(
            load("Big Sur Road.heic") { $0.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0]) })
        let level = try await Analyzer.analyze(load("Catalina Sunset.heic"))
        let tilted = try await Analyzer.analyze(
            load("Catalina Sunset.heic") { image in
                let rotated = image.transformed(by: CGAffineTransform(rotationAngle: 8 * .pi / 180))
                return rotated.cropped(to: rotated.extent.insetBy(dx: rotated.extent.width * 0.2, dy: rotated.extent.height * 0.2))
            })

        #expect(flat.signals.contrast < original.signals.contrast * 0.6)
        #expect(gray.signals.colorfulness < 0.02 && original.signals.colorfulness > 0.05)
        #expect((level.signals.horizonTilt ?? 0) < 2)  // Vision finds no horizon in a level sea: nothing to straighten
        #expect((tilted.signals.horizonTilt ?? 0) > 6)
    }

    @Test func framingPeaksOnThirdsAndGoldenCrossings() {
        #expect(Analyzer.framing(CGPoint(x: 1.0 / 3, y: 2.0 / 3)) == 1)
        #expect(Analyzer.framing(CGPoint(x: 0.618, y: 0.382)) == 1)
        #expect(Analyzer.framing(CGPoint(x: 0.5, y: 0.5)) < 0.2)
        #expect(Analyzer.framing(CGPoint(x: 0.02, y: 0.98)) == 0)
        // The bigger, more central face is the main person.
        #expect(
            Analyzer.prominence(CGRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2)) > Analyzer.prominence(CGRect(x: 0, y: 0, width: 0.22, height: 0.22)))
    }
}
