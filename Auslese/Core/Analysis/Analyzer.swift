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
    static let version = 6
    static let maxPixel = 1024
    /// The feature print is computed on a small copy: measured on edited sample images, 128 px keeps
    /// different scenes apart (min distance 0.67) while a blurred copy moves 0.58 instead of 0.85 away.
    static let printPixel = 128
    /// Faces narrower than this share of the frame are background people and ignored.
    static let minFaceWidth: CGFloat = 0.05
    /// Who is in a photo is told by the most prominent faces; more add cost, not information.
    static let maxFacePrints = 4
    /// Face prints are computed on a tiny copy of the portrait, for the same reason as `printPixel`. Measured
    /// on wallpaper spots: at 32 px a softer or brighter copy moves ≤ 0.31, another spot is ≥ 0.45 away;
    /// from 48 px on, a blurred copy can move farther than another spot is away.
    static let facePrintPixel = 32

    struct UnsupportedImage: Error {}

    @concurrent
    static func analyze(_ image: CGImage) async throws -> PhotoAnalysis {
        let small = downscaled(image, to: printPixel) ?? image
        async let print = ImageRequestHandler(small).perform(GenerateImageFeaturePrintRequest())
        let handler = ImageRequestHandler(image)
        let (landmarks, captures, aesthetics, smudge, horizon, saliency, document) = try await handler.perform(
            DetectFaceLandmarksRequest(),
            DetectFaceCaptureQualityRequest(),
            CalculateImageAestheticsScoresRequest(),
            DetectLensSmudgeRequest(),
            DetectHorizonRequest(),
            GenerateAttentionBasedSaliencyImageRequest(),
            DetectDocumentSegmentationRequest())

        let gray = try GrayImage(image)
        let size = CGSize(width: gray.width, height: gray.height)
        let faces = landmarks.filter { $0.boundingBox.width >= minFaceWidth }
            .sorted { prominence($0.boundingBox.cgRect) > prominence($1.boundingBox.cgRect) }
        let main = faces.first
        // Capture quality comes as separate observations; the one nearest the main face is the main person's.
        var qualities = captures.filter { $0.boundingBox.width >= minFaceWidth }
            .map { (center: center($0.boundingBox.cgRect), score: $0.captureQuality?.score) }
        let mainIndex = main.flatMap { face in
            qualities.indices.min { distance(qualities[$0].center, face) < distance(qualities[$1].center, face) }
        }
        let mainQuality = mainIndex.flatMap { qualities.remove(at: $0).score }
        let others = qualities.compactMap(\.score)
        func eyes(_ face: FaceObservation) -> Float? {
            guard let l = face.landmarks,
                let left = eyeOpenness(l.leftEye.pointsInImageCoordinates(size)),
                let right = eyeOpenness(l.rightEye.pointsInImageCoordinates(size))
            else { return nil }
            return (left + right) / 2
        }
        func mouth(_ face: FaceObservation) -> (smile: Float, open: Float)? {
            guard let l = face.landmarks else { return nil }
            return Analyzer.mouth(
                outer: l.outerLips.pointsInImageCoordinates(size), inner: l.innerLips.pointsInImageCoordinates(size),
                leftEye: l.leftEye.pointsInImageCoordinates(size), rightEye: l.rightEye.pointsInImageCoordinates(size))
        }
        let mouths = faces.map(mouth)
        let smiles = mouths.compactMap { $0?.smile }
        // Expressive: a mouth wide open (laughing, pulling a face), a head tilted far, arms thrown up.
        let bodies = faces.isEmpty ? [] : try await handler.perform(DetectHumanBodyPoseRequest())
        let expressions =
            zip(faces, mouths).map { face, mouth in
                max(ramp(mouth?.open ?? 0, 0.25, 0.6), ramp(Float(abs(face.roll.converted(to: .degrees).value)), 20, 40))
            } + bodies.map(raisedArms)
        let subject =
            main?.boundingBox.cgRect ?? saliency.salientObjects.map(\.boundingBox.cgRect).max { $0.width * $0.height < $1.width * $1.height }

        let coverage = document.map { area([$0.topLeft, $0.topRight, $0.bottomRight, $0.bottomLeft].map(\.cgPoint)) }
        var signals = QualitySignals(
            sharpness: gray.sharpness(),
            exposure: gray.exposure(),
            aesthetics: aesthetics.overallScore,
            lensClean: 1 - smudge.confidence,
            faceCount: faces.count,
            faceQuality: mainQuality,
            faceSharpness: main.map { gray.sharpness(in: $0.boundingBox.toImageCoordinates(size, origin: .upperLeft)) },
            eyesOpen: main.flatMap(eyes),
            othersEyesOpen: faces.dropFirst().compactMap(eyes).min(),
            othersFaceQuality: others.isEmpty ? nil : others.reduce(0, +) / Float(others.count),
            contrast: gray.contrast(),
            colorfulness: colorfulness(small),
            horizonTilt: horizon.map { Float(abs($0.angle.converted(to: .degrees).value)) },
            framing: subject.map { framing(center($0)) },
            smile: smiles.isEmpty ? nil : smiles.reduce(0, +) / Float(smiles.count),
            expression: faces.isEmpty ? nil : expressions.max(),
            brightness: gray.brightness(),
            isUtility: aesthetics.isUtility,
            document: coverage)
        // Pages of text look alike at any size a print sees; what they say tells them apart. Read only on documents.
        if signals.isDocument {
            var reading = RecognizeTextRequest()
            reading.recognitionLevel = .accurate
            signals.words = words(try await handler.perform(reading).compactMap { $0.topCandidates(1).first?.string })
        }

        return PhotoAnalysis(
            featurePrint: normalized(try await print),
            facePrints: try await facePrints(faces.prefix(maxFacePrints).map(\.boundingBox.cgRect), in: image),
            signals: signals)
    }

    /// The distinct words of a text, each kept only as a hash: enough to tell whether two pages say the same,
    /// never readable.
    static func words(_ lines: [String]) -> [UInt32] {
        let words = lines.joined(separator: " ").lowercased().split { !$0.isLetter && !$0.isNumber }.filter { $0.count >= 2 }
        return Set(words.map { String($0).utf8.reduce(2_166_136_261 as UInt32) { ($0 ^ UInt32($1)) &* 16_777_619 } }).sorted()
    }

    /// Area of a polygon in unit coordinates: the share of the frame it covers.
    static func area(_ corners: [CGPoint]) -> Float {
        let twice = zip(corners, corners.dropFirst() + corners.prefix(1)).reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y }
        return Float(min(1, abs(twice) / 2))
    }

    /// What each face looks like, to tell people apart: a feature print of the face with its hair and collar
    /// (`portrait`). Not recognition: it only says whether two faces look alike, which shots seconds apart
    /// need. `faces` in unit coordinates; L2-normalized like the scene print.
    static func facePrints(_ faces: [CGRect], in image: CGImage) async throws -> [[Float]] {
        var prints: [[Float]] = []
        for face in faces {
            let unit = portrait(around: face)  // Vision's origin is the lower left, CGImage's the upper left
            let (width, height) = (CGFloat(image.width), CGFloat(image.height))
            let rect = CGRect(x: unit.minX * width, y: (1 - unit.maxY) * height, width: unit.width * width, height: unit.height * height)
            guard let crop = image.cropping(to: rect.integral), let small = downscaled(crop, to: facePrintPixel) else { continue }
            prints.append(normalized(try await ImageRequestHandler(small).perform(GenerateImageFeaturePrintRequest())))
        }
        return prints
    }

    /// The face's box grown to twice its size, so hair and collar are part of the look; kept inside the frame.
    static func portrait(around face: CGRect) -> CGRect {
        face.insetBy(dx: -face.width / 2, dy: -face.height / 2).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    /// The mouth of one face, measured along the eye axis so head tilt doesn't matter. `smile`, 0…1: corners
    /// lifted toward the eyes and a mouth wide for the face. `open`: lip gap over mouth width, near 0 when closed.
    /// Geometry only; Vision has no smile detector. shortcut: thresholds from face proportions, not measured on
    /// labeled portraits; calibrate when a set exists.
    static func mouth(outer: [CGPoint], inner: [CGPoint], leftEye: [CGPoint], rightEye: [CGPoint]) -> (smile: Float, open: Float)? {
        guard outer.count >= 4, !leftEye.isEmpty, !rightEye.isEmpty else { return nil }
        let (l, r, center) = (centroid(leftEye), centroid(rightEye), centroid(outer))
        let eyes = hypot(r.x - l.x, r.y - l.y)
        guard eyes > 0 else { return nil }
        let u = CGPoint(x: (r.x - l.x) / eyes, y: (r.y - l.y) / eyes)
        func along(_ axis: CGPoint, _ p: CGPoint) -> CGFloat { (p.x - center.x) * axis.x + (p.y - center.y) * axis.y }
        let side = CGPoint(x: -u.y, y: u.x)
        let v = along(side, CGPoint(x: (l.x + r.x) / 2, y: (l.y + r.y) / 2)) >= 0 ? side : CGPoint(x: u.y, y: -u.x)  // toward the eyes
        func across(_ p: CGPoint) -> CGFloat { along(u, p) }
        func up(_ p: CGPoint) -> CGFloat { along(v, p) }
        let (left, right) = (outer.min { across($0) < across($1) }!, outer.max { across($0) < across($1) }!)
        let width = across(right) - across(left)
        guard width > 0 else { return nil }
        let lift = (up(left) + up(right)) / 2 / width
        let gap = inner.isEmpty ? 0 : (inner.map(up).max()! - inner.map(up).min()!) / width
        let smile = 0.5 * lift / 0.15 + 0.5 * (width / eyes - 0.85) / 0.25
        return (ramp(Float(smile), 0, 1), Float(gap))
    }

    /// 1 when both wrists are above the nose (cheering, jumping), 0.6 for one (waving), else 0.
    static func raisedArms(_ body: HumanBodyPoseObservation) -> Float {
        guard let nose = body.joint(for: .nose), nose.confidence > 0.3 else { return 0 }
        let raised = [HumanBodyPoseObservation.JointName.leftWrist, .rightWrist].filter { name in
            body.joint(for: name).map { $0.confidence > 0.3 && $0.location.y > nose.location.y } ?? false  // origin lower left
        }
        return [0, 0.6, 1][raised.count]
    }

    /// 0 at `low`, 1 at `high`, straight in between.
    static func ramp(_ value: Float, _ low: Float, _ high: Float) -> Float {
        min(1, max(0, (value - low) / (high - low)))
    }

    private static func centroid(_ points: [CGPoint]) -> CGPoint {
        CGPoint(x: points.map(\.x).reduce(0, +) / CGFloat(points.count), y: points.map(\.y).reduce(0, +) / CGFloat(points.count))
    }

    /// The largest face, discounted by how far it is from the middle (unit coordinates).
    static func prominence(_ face: CGRect) -> CGFloat {
        face.width * max(0, 1 - hypot(face.midX - 0.5, face.midY - 0.5))
    }

    /// 1 when `point` (unit coordinates) sits on a crossing of the thirds or golden-section lines,
    /// falling to 0 a fifth of the frame away. Symmetric, so it doesn't matter which corner is the origin.
    static func framing(_ point: CGPoint) -> Float {
        let lines: [CGFloat] = [1 / 3, 2 / 3, 0.382, 0.618]
        let dx = lines.map { abs(point.x - $0) }.min()!
        let dy = lines.map { abs(point.y - $0) }.min()!
        return Float(max(0, 1 - hypot(dx, dy) / 0.2))
    }

    /// Hasler and Süsstrunk's colorfulness: spread and strength of the red–green and yellow–blue
    /// opponent colors. 0 for a gray image, around 0.3 for a vivid one. Meant for a small copy.
    static func colorfulness(_ image: CGImage) -> Float {
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return 0 }
        var (redGreen, yellowBlue) = ([Float](), [Float]())
        redGreen.reserveCapacity(width * height)
        yellowBlue.reserveCapacity(width * height)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let (r, g, b) = (Float(pixels[i]) / 255, Float(pixels[i + 1]) / 255, Float(pixels[i + 2]) / 255)
            redGreen.append(r - g)
            yellowBlue.append((r + g) / 2 - b)
        }
        let (rg, yb) = (vDSP.mean(redGreen), vDSP.mean(yellowBlue))
        let spread = sqrt(max(0, vDSP.meanSquare(redGreen) - rg * rg) + max(0, vDSP.meanSquare(yellowBlue) - yb * yb))
        return spread + 0.3 * sqrt(rg * rg + yb * yb)
    }

    private static func center(_ rect: CGRect) -> CGPoint { CGPoint(x: rect.midX, y: rect.midY) }

    private static func distance(_ point: CGPoint, _ face: FaceObservation) -> CGFloat {
        let other = center(face.boundingBox.cgRect)
        return hypot(point.x - other.x, point.y - other.y)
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

    /// Mean luminance: 0 for a black frame, 1 for a white one.
    func brightness() -> Float { vDSP.mean(vDSP.integerToFloatingPoint(pixels, floatingPointType: Float.self)) / 255 }

    /// Standard deviation of the luminance over its full range: 0 for a flat gray frame, 0.5 at most.
    func contrast() -> Float {
        let values = vDSP.integerToFloatingPoint(pixels, floatingPointType: Float.self)
        let mean = vDSP.mean(values)
        return sqrt(max(0, vDSP.meanSquare(values) - mean * mean)) / 255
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
