//
//  MockSource.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreGraphics
import Foundation
import Synchronization

/// A made-up library of drawn photos whose groups are known, so measuring, calibration and screenshots
/// never touch Photos. Launch Auslese with `-AusleseMock <count>` to run on it; the app then keeps its
/// settings and database apart from the real ones.
///
/// Sessions happen days apart at one place each (sky, hills, light). A session has a few moments
/// minutes apart, each with its own subjects and framing; a moment has one to eight shots seconds
/// apart that differ by a little camera shake, exposure and, now and then, blur.
nonisolated final class MockSource: PhotoSource {
    /// Photos to run the app on, from `-AusleseMock <count>`; 0 runs it on the real library.
    static let launchCount = UserDefaults.standard.integer(forKey: "AusleseMock")

    /// Newest first, like Photos.
    let assets: [PhotoAsset]
    private let byID: [String: PhotoAsset]
    private let removed = Mutex<Set<String>>([])

    init(count: Int, seed: UInt64 = 7) {
        var random = SplitMix(seed: seed)
        var assets: [PhotoAsset] = []
        var time = Date.now.timeIntervalSinceReferenceDate - 3600
        var session = 0
        var moment = 0
        while assets.count < count {
            for _ in 0..<Int.random(in: 1...5, using: &random) where assets.count < count {
                let shots = min(count - assets.count, [1, 1, 2, 2, 3, 3, 4, 5, 6, 8].randomElement(using: &random)!)
                let burst = shots >= 5 && Bool.random(using: &random)
                let (width, height) = [(4032, 3024), (4032, 3024), (4032, 3024), (3024, 4032), (4032, 2268)].randomElement(using: &random)!
                for shot in 0..<shots {
                    assets.append(
                        PhotoAsset(
                            id: "mock-\(session)-\(moment)-\(shot)", creationDate: Date(timeIntervalSinceReferenceDate: time),
                            modificationDate: nil, pixelWidth: width, pixelHeight: height,
                            burstID: burst ? "mock-burst-\(moment)" : nil, isFavorite: random.next() % 40 == 0))
                    time -= burst ? 0.3 : .random(in: 1...6, using: &random)
                }
                moment += 1
                time -= .random(in: 120...1200, using: &random)
            }
            session += 1
            time -= .random(in: 6 * 3600...5 * 86400, using: &random)
        }
        self.assets = assets
        byID = Dictionary(uniqueKeysWithValues: assets.map { ($0.id, $0) })
    }

    /// The moment a photo was taken in: photos of one moment belong in one group.
    static func moment(of id: String) -> String { String(id[..<(id.lastIndex(of: "-") ?? id.endIndex)]) }

    private var current: [PhotoAsset] {
        let removed = removed.withLock { $0 }
        return assets.filter { !removed.contains($0.id) }
    }

    // MARK: PhotoSource

    /// Made-up photos need no permission.
    func access() -> PhotoAccess { .authorized }

    func requestAccess() async -> PhotoAccess { .authorized }

    func collections() async -> [PhotoCollection] {
        let current = current
        return Self.albums.map { album in
            PhotoCollection(
                id: album, title: album, isSmart: false, count: current.count { Self.album(of: $0.id) == album }, symbol: "rectangle.stack")
        }
    }

    func assets(in scope: ScanScope) async -> [PhotoAsset] {
        current.filter { asset in
            let date = asset.creationDate ?? .distantPast
            return (scope.collectionID == nil || scope.collectionID == Self.album(of: asset.id)) && date >= scope.start ?? .distantPast
                && date <= scope.end ?? .distantFuture
        }
    }

    @concurrent
    func image(for id: String, maxPixel: Int, allowNetwork: Bool, progress: (@Sendable (Double) -> Void)?) async -> ImageLoad {
        guard !Task.isCancelled else { return .cancelled }
        guard let asset = byID[id] else { return .failed }
        // Drawn photos look the same at any size; 2048 is what the app counts as full quality.
        let scale = Double(min(maxPixel, 2048)) / Double(max(asset.pixelWidth, asset.pixelHeight))
        return Self.draw(id: id, width: Int(Double(asset.pixelWidth) * scale), height: Int(Double(asset.pixelHeight) * scale))
            .map(ImageLoad.image) ?? .failed
    }

    func fileSizes(for ids: [String]) async -> [String: Int64] {
        Dictionary(uniqueKeysWithValues: ids.map { ($0, 2_000_000 + Int64(Self.seed($0) % 4_000_000)) })
    }

    func existing(_ ids: [String]) async -> Set<String> { Set(ids).intersection(current.map(\.id)) }

    func remove(_ ids: [String]) async throws { removed.withLock { $0.formUnion(ids) } }

    /// Albums aren't drawn: collected photos simply stay in the library.
    func collect(_ ids: [String], inAlbum title: String) async throws {}

    func changes() -> AsyncStream<Void> { AsyncStream { _ in } }

    // MARK: Drawing

    /// Every few sessions form a trip album; place names need no translation in screenshots.
    private static let albums = ["Lisboa", "Dolomiti"]

    private static func album(of id: String) -> String? {
        guard let session = Int(id.split(separator: "-")[1]) else { return nil }
        return session % 5 == 0 ? albums[0] : session % 7 == 3 ? albums[1] : nil
    }

    /// Stable across launches, unlike `Hasher`.
    private static func seed(_ text: some StringProtocol) -> UInt64 {
        text.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }

    /// Place from the session, subjects and framing from the moment, shake, light and blur from the shot.
    static func draw(id: String, width: Int, height: Int) -> CGImage? {
        let parts = id.split(separator: "-")
        guard parts.count == 4 else { return nil }
        var place = SplitMix(seed: seed(parts[1]))
        var scene = SplitMix(seed: seed(parts[1] + "-" + parts[2]))
        var shot = SplitMix(seed: seed(id))
        let blurred = parts[3] != "0" && shot.next() % 5 == 0
        // A blurred shot is drawn small and scaled up, which softens edges like camera shake does.
        let factor = blurred ? 8 : 1
        let (w, h) = (max(width / factor, 8), max(height / factor, 8))
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard
            let context = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }

        // Framing: the moment picks a zoom and pan; each shot shakes a little around it.
        let zoom = Double.random(in: 1...1.35, using: &scene) * Double.random(in: 0.98...1.02, using: &shot)
        let panX = Double.random(in: -0.12...0.12, using: &scene) + .random(in: -0.025...0.025, using: &shot)
        let panY = Double.random(in: -0.08...0.08, using: &scene) + .random(in: -0.02...0.02, using: &shot)
        let (cw, ch) = (CGFloat(w), CGFloat(h))
        context.translateBy(x: cw / 2, y: ch / 2)
        context.scaleBy(x: zoom, y: zoom)
        context.translateBy(x: -cw / 2 + panX * cw, y: -ch / 2 + panY * ch)

        // Place: sky, sun and hills.
        let hue = Double.random(in: 0..<1, using: &place)
        let light = Double.random(in: 0.55...1, using: &place)
        let sky = [color(hue, 0.75, light * 0.8), color(hue + 0.08, 0.35, light)]
        if let gradient = CGGradient(colorsSpace: space, colors: sky as CFArray, locations: [0, 1]) {
            context.drawLinearGradient(
                gradient, start: CGPoint(x: 0, y: -ch * 0.2), end: CGPoint(x: 0, y: ch * 1.2),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        context.setFillColor(color(hue + 0.12, 0.2, 1, alpha: 0.9))
        let sun = CGFloat.random(in: 0.06...0.14, using: &place) * cw
        context.fillEllipse(
            in: CGRect(x: .random(in: 0...0.8, using: &place) * cw, y: .random(in: 0.6...0.85, using: &place) * ch, width: sun, height: sun))
        for layer in 0..<3 {
            context.setFillColor(color(hue + 0.3 + Double(layer) * 0.05, 0.5, light * (0.55 - Double(layer) * 0.14)))
            var points = [CGPoint(x: -cw * 0.3, y: -ch * 0.3)]
            for step in 0...8 {
                points.append(
                    CGPoint(
                        x: -cw * 0.3 + cw * 1.6 * CGFloat(step) / 8, y: ch * (0.5 - Double(layer) * 0.13 + .random(in: -0.08...0.1, using: &place))))
            }
            points.append(CGPoint(x: cw * 1.3, y: -ch * 0.3))
            context.addLines(between: points)
            context.fillPath()
        }

        // Moment: one to three subjects; each shot moves them a little.
        for _ in 0..<Int.random(in: 1...3, using: &scene) {
            let x = CGFloat.random(in: 0.15...0.85, using: &scene) * cw + .random(in: -0.015...0.015, using: &shot) * cw
            let y = CGFloat.random(in: 0.08...0.3, using: &scene) * ch
            let size = CGFloat.random(in: 0.12...0.3, using: &scene) * ch
            context.setFillColor(color(.random(in: 0..<1, using: &scene), 0.7, 0.85))
            switch scene.next() % 3 {
            case 0:  // a figure: body and head
                context.fill(CGRect(x: x - size * 0.18, y: y, width: size * 0.36, height: size * 0.7))
                context.fillEllipse(in: CGRect(x: x - size * 0.15, y: y + size * 0.72, width: size * 0.3, height: size * 0.3))
            case 1:  // a tree
                context.fill(CGRect(x: x - size * 0.05, y: y, width: size * 0.1, height: size * 0.5))
                context.fillEllipse(in: CGRect(x: x - size * 0.35, y: y + size * 0.35, width: size * 0.7, height: size * 0.65))
            default:  // a house
                context.fill(CGRect(x: x - size * 0.4, y: y, width: size * 0.8, height: size * 0.55))
                context.addLines(between: [
                    CGPoint(x: x - size * 0.5, y: y + size * 0.55), CGPoint(x: x, y: y + size), CGPoint(x: x + size * 0.5, y: y + size * 0.55),
                ])
                context.fillPath()
            }
        }

        // Shot: exposure drifts a little; now and then much more.
        let exposure = shot.next() % 6 == 0 ? Double.random(in: -0.45...0.35, using: &shot) : .random(in: -0.08...0.08, using: &shot)
        context.setFillColor(CGColor(gray: exposure > 0 ? 1 : 0, alpha: abs(exposure)))
        context.fill(CGRect(x: -cw, y: -ch, width: cw * 3, height: ch * 3))

        guard let image = context.makeImage() else { return nil }
        guard blurred else { return image }
        guard
            let large = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        large.interpolationQuality = .high
        large.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return large.makeImage()
    }

    /// HSB to sRGB (CoreGraphics has none); any hue wraps around. Previews draw with it too.
    static func color(_ hue: Double, _ saturation: Double, _ brightness: Double, alpha: Double = 1) -> CGColor {
        let hue = hue - hue.rounded(.down)
        let sector = hue * 6 - (hue * 6).rounded(.down)
        let (v, p) = (brightness, brightness * (1 - saturation))
        let (q, t) = (brightness * (1 - sector * saturation), brightness * (1 - (1 - sector) * saturation))
        let (r, g, b) = [(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)][Int(hue * 6) % 6]
        return CGColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}

/// Fast, seeded and stable across launches; good enough for made-up data.
nonisolated struct SplitMix: RandomNumberGenerator {
    var seed: UInt64

    mutating func next() -> UInt64 {
        seed &+= 0x9E37_79B9_7F4A_7C15
        var z = seed
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
