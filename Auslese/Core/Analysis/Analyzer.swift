//
//  Analyzer.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Accelerate
import CoreGraphics
import Vision

/// Turns one image into a feature print and quality signals. Runs entirely on device.
nonisolated enum Analyzer {
    /// Bump when the analysis changes so cached results are recomputed.
    static let version: Int32 = 1
    static let maxPixel = 1024
    /// The feature print is computed on a small copy: measured on edited sample images, 128 px keeps
    /// different scenes apart (min distance 0.67) while a blurred copy moves 0.58 instead of 0.85 away.
    static let printPixel = 128
    /// Faces narrower than this share of the frame are background people and ignored.
    static let minFaceWidth: CGFloat = 0.05

    struct UnsupportedImage: Error {}

    @concurrent
    static func analyze(_ image: CGImage) async throws -> PhotoAnalysis {
        async let print = ImageRequestHandler(downscaled(image, to: printPixel) ?? image).perform(GenerateImageFeaturePrintRequest())
        let (landmarks, captures, aesthetics, smudge) = try await ImageRequestHandler(image).perform(
            DetectFaceLandmarksRequest(),
            DetectFaceCaptureQualityRequest(),
            CalculateImageAestheticsScoresRequest(),
            DetectLensSmudgeRequest())

        let gray = try GrayImage(image)
        let size = CGSize(width: gray.width, height: gray.height)
        let faces = landmarks.filter { $0.boundingBox.width >= minFaceWidth }
        let qualities = captures.filter { $0.boundingBox.width >= minFaceWidth }.compactMap { $0.captureQuality?.score }
        let largest = faces.max { $0.boundingBox.width < $1.boundingBox.width }
        let eyes = faces.compactMap { face -> Float? in
            guard let l = face.landmarks,
                let left = eyeOpenness(l.leftEye.pointsInImageCoordinates(size)),
                let right = eyeOpenness(l.rightEye.pointsInImageCoordinates(size))
            else { return nil }
            return (left + right) / 2
        }

        return PhotoAnalysis(
            featurePrint: normalized(try await print),
            signals: QualitySignals(
                sharpness: gray.sharpness(),
                exposure: gray.exposure(),
                aesthetics: aesthetics.overallScore,
                lensClean: 1 - smudge.confidence,
                faceCount: faces.count,
                faceQuality: qualities.isEmpty ? nil : qualities.reduce(0, +) / Float(qualities.count),
                faceSharpness: largest.map { gray.sharpness(in: $0.boundingBox.toImageCoordinates(size, origin: .upperLeft)) },
                eyesOpen: eyes.min()))
    }

    static func downscaled(_ image: CGImage, to side: Int) -> CGImage? {
        let scale = min(1, Double(side) / Double(max(image.width, image.height)))
        let (width, height) = (max(1, Int(Double(image.width) * scale)), max(1, Int(Double(image.height) * scale)))
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    static func normalized(_ print: FeaturePrintObservation) -> [Float] {
        let raw: [Float] = print.data.withUnsafeBytes { bytes in
            print.elementType == .double
                ? bytes.bindMemory(to: Double.self).map(Float.init)
                : Array(bytes.bindMemory(to: Float.self))
        }
        let length = sqrt(vDSP.sumOfSquares(raw))
        return length > 0 ? vDSP.divide(raw, length) : raw
    }

    /// Eye height over eye width, measured along the eye's own axis so head tilt doesn't matter.
    /// Open eyes land around 0.25–0.35, closed ones near 0.1.
    static func eyeOpenness(_ points: [CGPoint]) -> Float? {
        guard points.count >= 4 else { return nil }
        var (a, b, width) = (points[0], points[0], CGFloat(0))
        for p in points {
            for q in points where hypot(p.x - q.x, p.y - q.y) > width {
                (a, b, width) = (p, q, hypot(p.x - q.x, p.y - q.y))
            }
        }
        guard width > 0 else { return nil }
        let offsets = points.map { p in ((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)) / width }
        return Float((offsets.max()! - offsets.min()!) / width)
    }
}

/// 8-bit luminance copy of an image, top row first, at most `Analyzer.maxPixel` on the long side.
nonisolated struct GrayImage {
    let width: Int
    let height: Int
    private(set) var pixels: [UInt8]

    init(_ image: CGImage) throws {
        let scale = min(1, Double(Analyzer.maxPixel) / Double(max(image.width, image.height)))
        let width = max(1, Int(Double(image.width) * scale))
        let height = max(1, Int(Double(image.height) * scale))
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { throw Analyzer.UnsupportedImage() }
        (self.width, self.height, self.pixels) = (width, height, pixels)
    }

    /// Log variance of the Laplacian inside `rect` (top-left pixel coordinates). Higher is sharper.
    func sharpness(in rect: CGRect? = nil) -> Float {
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let r = (rect ?? bounds).integral.intersection(bounds)
        let (w, h) = (Int(r.width), Int(r.height))
        guard w >= 8, h >= 8 else { return 0 }
        var floats = [Float](repeating: 0, count: w * h)
        var laplacian = [Float](repeating: 0, count: w * h)
        pixels.withUnsafeBytes { source in
            floats.withUnsafeMutableBytes { floatBytes in
                laplacian.withUnsafeMutableBytes { outBytes in
                    var src = vImage_Buffer(
                        data: UnsafeMutableRawPointer(mutating: source.baseAddress! + Int(r.minY) * width + Int(r.minX)),
                        height: vImagePixelCount(h), width: vImagePixelCount(w), rowBytes: width)
                    var f = vImage_Buffer(data: floatBytes.baseAddress, height: vImagePixelCount(h), width: vImagePixelCount(w), rowBytes: w * 4)
                    var out = vImage_Buffer(data: outBytes.baseAddress, height: vImagePixelCount(h), width: vImagePixelCount(w), rowBytes: w * 4)
                    vImageConvert_Planar8toPlanarF(&src, &f, 255, 0, vImage_Flags(kvImageNoFlags))
                    let kernel: [Float] = [0, 1, 0, 1, -4, 1, 0, 1, 0]
                    vImageConvolve_PlanarF(&f, &out, nil, 0, 0, kernel, 3, 3, 0, vImage_Flags(kvImageEdgeExtend))
                }
            }
        }
        let mean = vDSP.mean(laplacian)
        return log(max(0, vDSP.meanSquare(laplacian) - mean * mean) + 1)
    }

    /// 1 for a well-exposed frame; lower for clipped highlights/shadows or extreme brightness.
    func exposure() -> Float {
        var histogram = [vImagePixelCount](repeating: 0, count: 256)
        pixels.withUnsafeBytes { source in
            var src = vImage_Buffer(
                data: UnsafeMutableRawPointer(mutating: source.baseAddress!),
                height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: width)
            _ = histogram.withUnsafeMutableBufferPointer { vImageHistogramCalculation_Planar8(&src, $0.baseAddress!, vImage_Flags(kvImageNoFlags)) }
        }
        let total = Float(width * height)
        let mean = histogram.enumerated().reduce(Float(0)) { $0 + Float($1.offset) * Float($1.element) } / total / 255
        let clipped = Float(histogram[0...3].reduce(0, +) + histogram[252...255].reduce(0, +)) / total
        return max(0, 1 - 2 * abs(mean - 0.5) - 3 * clipped)
    }
}
