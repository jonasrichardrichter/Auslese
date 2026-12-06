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
        #expect(original.signals.faceCount == 0 && original.signals.eyesOpen == nil && original.facePrints.isEmpty)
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

    /// Smiles and open mouths are told by the mouth's shape against the eyes, whichever way the head is turned.
    @Test func smilesAndOpenMouthsAreToldWhateverTheTilt() throws {
        let eyes = ([CGPoint(x: -1.1, y: 0), CGPoint(x: -0.9, y: 0)], [CGPoint(x: 0.9, y: 0), CGPoint(x: 1.1, y: 0)])
        func lips(corners y: CGFloat, half: CGFloat) -> [CGPoint] {
            [CGPoint(x: -half, y: y), CGPoint(x: half, y: y)]
                + [-0.4, 0, 0.4].map { CGPoint(x: $0, y: -1.4) } + [-0.4, 0, 0.4].map { CGPoint(x: $0, y: -1.67) }
        }
        let closed = [-0.6, 0, 0.6].map { CGPoint(x: $0, y: -1.52) }
        let open = closed + [CGPoint(x: 0, y: -2.3)]
        func measure(_ outer: [CGPoint], _ inner: [CGPoint], _ turn: CGAffineTransform = .identity) throws -> (smile: Float, open: Float) {
            func t(_ points: [CGPoint]) -> [CGPoint] { points.map { $0.applying(turn) } }
            return try #require(Analyzer.mouth(outer: t(outer), inner: t(inner), leftEye: t(eyes.0), rightEye: t(eyes.1)))
        }
        let neutral = try measure(lips(corners: -1.53, half: 0.85), closed)
        let smiling = try measure(lips(corners: -1.3, half: 1.1), closed)
        let laughing = try measure(lips(corners: -1.3, half: 1.1), open)
        #expect(neutral.smile < 0.1 && smiling.smile > 0.6 && neutral.open < 0.05 && laughing.open > 0.3)
        // Tilted, upside down, or with the origin at the top instead of the bottom.
        for turn in [CGAffineTransform(rotationAngle: 0.5), CGAffineTransform(rotationAngle: .pi), CGAffineTransform(scaleX: 1, y: -1)] {
            let turned = try measure(lips(corners: -1.3, half: 1.1), open, turn)
            #expect(abs(turned.smile - laughing.smile) < 1e-4 && abs(turned.open - laughing.open) < 1e-4)
        }
    }

    /// Face prints look only at their part of the frame: a softer copy of the same spot stays the same "person",
    /// another spot of the picture doesn't. Measured on wallpapers, as no portraits ship with the system.
    @Test func facePrintsLookAtTheirOwnRegion() async throws {
        let regions = [CGRect(x: 0.15, y: 0.15, width: 0.12, height: 0.16), CGRect(x: 0.7, y: 0.6, width: 0.12, height: 0.16)]
        let names = try FileManager.default.contentsOfDirectory(atPath: wallpapers).filter { $0.hasSuffix(".heic") }.sorted().prefix(8)
        var (same, other) = ([Float](), [Float]())
        for name in names {
            let prints = try await Analyzer.facePrints(regions, in: load(name))
            let softer = try await Analyzer.facePrints(regions, in: load(name) { $0.applyingGaussianBlur(sigma: 1.5).cropped(to: $0.extent) })
            let brighter = try await Analyzer.facePrints(
                regions, in: load(name) { $0.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.4]) })
            same += [Grouper.distance(prints[0], softer[0]), Grouper.distance(prints[0], brighter[0])]
            other.append(Grouper.distance(prints[0], prints[1]))
        }
        #expect(same.max()! < Grouper.samePerson && other.min()! > Grouper.samePerson)
        let grown = Analyzer.portrait(around: CGRect(x: 0.9, y: 0.9, width: 0.2, height: 0.2))
        #expect(abs(grown.minX - 0.8) < 1e-9 && abs(grown.maxX - 1) < 1e-9 && abs(grown.width - 0.2) < 1e-9)
    }
}
