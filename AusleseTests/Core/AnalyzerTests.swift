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
}
