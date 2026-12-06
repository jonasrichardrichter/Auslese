//
//  MockSource.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreGraphics
import CoreText
import Foundation
import Synchronization

/// A made-up library of drawn photos whose groups are known, so measuring, calibration and screenshots
/// never touch Photos. Launch Auslese with `-AusleseMock <count>` to run on it; the app then keeps its
/// settings and database apart from the real ones.
///
/// Sessions happen days apart at one place each (sky, hills, light). A session has a few moments
/// minutes apart, each with its own subjects and framing; a moment has one to eight shots seconds
/// apart that differ by a little camera shake, exposure and, now and then, blur. Larger moments are
/// sometimes a series a third of a second apart, with or without a burst id (a camera has none).
///
/// Every fourth session is screenshots instead (`screen-…`): pages of one app that look alike but show
/// different messages, each taken once or a few times. Now and then a single photo comes back as a copy
/// (`copy-…`) at half the size, at its original's time or much later, as messengers and exports do.
/// Some moments are a page shot two or three times (`doc-…`) or an exposure bracket (`bracket-…`), and every
/// third session has a misfire (`miss-…`): a pocket shot, a blown-out frame or one blurred throughout.
nonisolated final class MockSource: PhotoSource {
    /// Photos to run the app on, from `-AusleseMock <count>`; 0 runs it on the real library.
    static let launchCount = UserDefaults.standard.integer(forKey: "AusleseMock")

    /// Newest first, like Photos.
    let assets: [PhotoAsset]
    /// Moments shot as a series, a third of a second apart: they should group as a burst.
    let series: Set<String>
    private let byID: [String: PhotoAsset]
    private let removed = Mutex<Set<String>>([])

    init(count: Int, seed: UInt64 = 7) {
        var random = SplitMix(seed: seed)
        var assets: [PhotoAsset] = []
        var series: Set<String> = []
        var copies: [PhotoAsset] = []
        let start = Date.now.timeIntervalSinceReferenceDate - 3600
        var time = start
        var session = 0
        var moment = 0
        while assets.count + copies.count < count {
            let left = { count - assets.count - copies.count }
            if session % 4 == 3 {
                for page in 0..<Int.random(in: 3...6, using: &random) where left() > 0 {
                    for shot in 0..<min(left(), [1, 1, 2, 3].randomElement(using: &random)!) {
                        assets.append(
                            PhotoAsset(
                                id: "screen-\(session)-\(page)-\(shot)", creationDate: Date(timeIntervalSinceReferenceDate: time),
                                modificationDate: nil, pixelWidth: 1179, pixelHeight: 2556, burstID: nil, isFavorite: false, isScreenshot: true))
                        time -= .random(in: 1...3, using: &random)
                    }
                    time -= .random(in: 5...40, using: &random)
                }
            } else {
                if random.next() % 3 == 0, left() > 0 {
                    assets.append(
                        PhotoAsset(
                            id: "miss-\(session)-\(moment)-0", creationDate: Date(timeIntervalSinceReferenceDate: time), modificationDate: nil,
                            pixelWidth: 4032, pixelHeight: 3024, burstID: nil, isFavorite: false))
                    moment += 1
                    time -= .random(in: 120...1200, using: &random)
                }
                for _ in 0..<Int.random(in: 1...5, using: &random) where left() > 0 {
                    let special = random.next() % 14
                    if special < 2 {  // a page shot a few times, or a bracket half a second apart
                        let (prefix, shots, gap) = special == 0 ? ("doc", Int.random(in: 2...3, using: &random), 3.0) : ("bracket", 3, 0.5)
                        for shot in 0..<min(left(), shots) {
                            assets.append(
                                PhotoAsset(
                                    id: "\(prefix)-\(session)-\(moment)-\(shot)", creationDate: Date(timeIntervalSinceReferenceDate: time),
                                    modificationDate: nil, pixelWidth: special == 0 ? 3024 : 4032, pixelHeight: special == 0 ? 4032 : 3024,
                                    burstID: nil,
                                    isFavorite: false))
                            time -= gap
                        }
                        moment += 1
                        time -= .random(in: 120...1200, using: &random)
                        continue
                    }
                    let shots = min(left(), [1, 1, 2, 2, 3, 3, 4, 5, 6, 8].randomElement(using: &random)!)
                    let isSeries = shots >= 5 && Bool.random(using: &random)
                    let burst = isSeries && Bool.random(using: &random)
                    if isSeries { series.insert("mock-\(session)-\(moment)") }
                    let (width, height) = [(4032, 3024), (4032, 3024), (4032, 3024), (3024, 4032), (4032, 2268)].randomElement(using: &random)!
                    for shot in 0..<shots {
                        let photo = PhotoAsset(
                            id: "mock-\(session)-\(moment)-\(shot)", creationDate: Date(timeIntervalSinceReferenceDate: time),
                            modificationDate: nil, pixelWidth: width, pixelHeight: height,
                            burstID: burst ? "mock-burst-\(moment)" : nil, isFavorite: random.next() % 40 == 0)
                        assets.append(photo)
                        if shots == 1, random.next() % 6 == 0, left() > 0 {
                            // Sent back by a messenger at the same capture time, or exported and imported again later.
                            let later = Bool.random(using: &random)
                            copies.append(
                                PhotoAsset(
                                    id: "copy-\(session)-\(moment)-\(shot)",
                                    creationDate: later ? Date(timeIntervalSinceReferenceDate: start + Double(copies.count)) : photo.creationDate,
                                    modificationDate: nil, pixelWidth: width / 2, pixelHeight: height / 2, burstID: nil, isFavorite: false))
                        }
                        time -= isSeries ? 0.3 : .random(in: 1...6, using: &random)
                    }
                    moment += 1
                    time -= .random(in: 120...1200, using: &random)
                }
            }
            session += 1
            time -= .random(in: 6 * 3600...5 * 86400, using: &random)
        }
        self.assets = (assets + copies).sorted { ($0.creationDate!, $0.id) > ($1.creationDate!, $1.id) }
        self.series = series
        byID = Dictionary(uniqueKeysWithValues: self.assets.map { ($0.id, $0) })
    }

    /// The moment a photo was taken in: photos of one moment belong in one group, a copy with its original.
    static func moment(of id: String) -> String {
        let original = original(of: id)
        return String(original[..<(original.lastIndex(of: "-") ?? original.endIndex)])
    }

    /// A copy's original; any other photo is its own.
    static func original(of id: String) -> String { id.hasPrefix("copy-") ? "mock-" + id.dropFirst(5) : id }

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
        guard id.hasPrefix("mock-"), let session = Int(id.split(separator: "-")[1]) else { return nil }
        return session % 5 == 0 ? albums[0] : session % 7 == 3 ? albums[1] : nil
    }

    /// Stable across launches, unlike `Hasher`.
    private static func seed(_ text: some StringProtocol) -> UInt64 {
        text.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }

    /// Place from the session, subjects and framing from the moment, shake, light and blur from the shot.
    /// A copy looks like its original; a screenshot is drawn by `drawScreen`.
    static func draw(id: String, width: Int, height: Int) -> CGImage? {
        if id.hasPrefix("screen-") { return drawScreen(id: id, width: width, height: height) }
        if id.hasPrefix("doc-") { return drawPage(id: id, width: width, height: height) }
        if id.hasPrefix("miss-") { return drawMisfire(id: id, width: width, height: height) }
        return drawPhoto(id: original(of: id), width: width, height: height)
    }

    /// A landscape; `blur` > 1 draws it that much smaller and scales it up.
    private static func drawPhoto(id: String, width: Int, height: Int, blur: Int? = nil) -> CGImage? {
        let parts = id.split(separator: "-")
        guard parts.count == 4 else { return nil }
        var place = SplitMix(seed: seed(parts[1]))
        var scene = SplitMix(seed: seed(parts[1] + "-" + parts[2]))
        var shot = SplitMix(seed: seed(id))
        let blurred = parts[3] != "0" && shot.next() % 5 == 0  // as `isBlurred`
        // A blurred shot is drawn small and scaled up, which softens edges like camera shake does.
        let factor = blur ?? (blurred && parts[0] != "bracket" ? 8 : 1)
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

        // Shot: exposure drifts a little; now and then much more. A bracket steps it: as shot, darker, brighter.
        var exposure = shot.next() % 6 == 0 ? Double.random(in: -0.45...0.35, using: &shot) : .random(in: -0.08...0.08, using: &shot)
        if parts[0] == "bracket" { exposure = [0, -0.4, 0.35][(Int(parts[3]) ?? 0) % 3] }
        context.setFillColor(CGColor(gray: exposure > 0 ? 1 : 0, alpha: abs(exposure)))
        context.fill(CGRect(x: -cw, y: -ch, width: cw * 3, height: ch * 3))
        // White balance drifts a little warmer or cooler from shot to shot: a look no named signal measures.
        let warmth = warmth(of: id)
        context.setFillColor(warmth > 0 ? color(0.08, 0.9, 1, alpha: warmth * 0.12) : color(0.6, 0.9, 1, alpha: -warmth * 0.12))
        context.fill(CGRect(x: -cw, y: -ch, width: cw * 3, height: ch * 3))

        guard let image = context.makeImage() else { return nil }
        return factor > 1 ? scaled(image, width: width, height: height) : image
    }

    private static func scaled(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        guard
            let large = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        large.interpolationQuality = .high
        large.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return large.makeImage()
    }

    /// A printed page on a table: the table from the session, the text from the moment; each shot holds the camera
    /// a little differently, so the page comes out larger or smaller, turned a little, now and then shaken.
    static func drawPage(id: String, width: Int, height: Int) -> CGImage? {
        let parts = id.split(separator: "-")
        let factor = isBlurred(id) ? 6 : 1
        let (w, h) = (max(width / factor, 8), max(height / factor, 8))
        guard parts.count == 4,
            let context = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        var table = SplitMix(seed: seed(parts[1]))
        var page = SplitMix(seed: seed(parts[1] + "-" + parts[2]))
        var shot = SplitMix(seed: seed(id))
        let (cw, ch) = (CGFloat(w), CGFloat(h))
        context.setFillColor(color(.random(in: 0.05...0.12, using: &table), 0.5, .random(in: 0.25...0.45, using: &table)))
        context.fill(CGRect(x: 0, y: 0, width: cw, height: ch))
        let size = CGFloat.random(in: 0.55...0.85, using: &shot)
        context.translateBy(x: cw * (0.5 + .random(in: -0.06...0.06, using: &shot)), y: ch * (0.5 + .random(in: -0.04...0.04, using: &shot)))
        context.rotate(by: .random(in: -0.12...0.12, using: &shot))
        let paper = CGRect(x: -cw * size / 2, y: -ch * size / 2, width: cw * size, height: ch * size)
        context.setFillColor(CGColor(gray: 0.96, alpha: 1))
        context.fill(paper)
        let words = ["Invoice", "total", "date", "amount", "tax", "item", "qty", "price", "receipt", "order", "number", "payment", "due", "account"]
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, paper.height * 0.024, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.12, alpha: 1),
        ]
        var y = paper.maxY - paper.height * 0.1
        while y > paper.minY + paper.height * 0.08 {
            let text =
                (0..<Int.random(in: 2...6, using: &page)).map { _ in words.randomElement(using: &page)! }.joined(separator: " ")
                + " \(Int.random(in: 100...99_999, using: &page))"
            context.textPosition = CGPoint(x: paper.minX + paper.width * 0.1, y: y)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes)), context)
            y -= paper.height * (page.next() % 7 == 0 ? 0.07 : 0.04)
        }
        guard let image = context.makeImage() else { return nil }
        return factor > 1 ? scaled(image, width: width, height: height) : image
    }

    /// What went wrong, from the moment: a pocket shot (nearly black), a blown-out frame (nearly white) or a
    /// landscape blurred throughout.
    static func drawMisfire(id: String, width: Int, height: Int) -> CGImage? {
        let parts = id.split(separator: "-")
        guard parts.count == 4, let moment = Int(parts[2]) else { return nil }
        if moment % 3 == 2 { return drawPhoto(id: "mock-\(parts[1])-\(parts[2])-0", width: width, height: height, blur: 40) }
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        let dark = moment % 3 == 0
        var shot = SplitMix(seed: seed(id))
        context.setFillColor(CGColor(gray: dark ? 0.03 : 0.97, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // A faint glow of fabric or sky.
        context.setFillColor(dark ? color(.random(in: 0..<1, using: &shot), 0.4, 0.08, alpha: 0.6) : CGColor(gray: 1, alpha: 0.8))
        let radius = CGFloat(width) * .random(in: 0.2...0.5, using: &shot)
        context.fillEllipse(
            in: CGRect(
                x: .random(in: 0...1, using: &shot) * CGFloat(width) - radius, y: .random(in: 0...1, using: &shot) * CGFloat(height) - radius,
                width: radius * 2, height: radius * 2))
        return context.makeImage()
    }

    /// A chat screen: the app's bars and colors from the session, the messages from the page, a slightly different
    /// scroll position from the shot. Pages of one app share everything but their messages.
    static func drawScreen(id: String, width: Int, height: Int) -> CGImage? {
        let parts = id.split(separator: "-")
        guard parts.count == 4,
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        var app = SplitMix(seed: seed(parts[1]))
        var page = SplitMix(seed: seed(parts[1] + "-" + parts[2]))
        var shot = SplitMix(seed: seed(id))
        let (w, h) = (CGFloat(width), CGFloat(height))
        let hue = Double.random(in: 0..<1, using: &app)
        let dark = Bool.random(using: &app)
        context.setFillColor(CGColor(gray: dark ? 0.08 : 0.97, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        // Messages, newest at the bottom; the shot scrolls a little.
        var y = h * 0.12 + CGFloat.random(in: 0...0.012, using: &shot) * h
        while y < h * 0.84 {
            let mine = Bool.random(using: &page)
            let lines = Int.random(in: 1...4, using: &page)
            let bubble = CGSize(width: .random(in: 0.3...0.72, using: &page) * w, height: (0.028 + 0.022 * CGFloat(lines)) * h)
            let x = mine ? w * 0.95 - bubble.width : w * 0.05
            context.setFillColor(mine ? color(hue, 0.7, 0.9) : CGColor(gray: dark ? 0.22 : 0.88, alpha: 1))
            context.addPath(
                CGPath(
                    roundedRect: CGRect(x: x, y: y, width: bubble.width, height: bubble.height), cornerWidth: h * 0.018, cornerHeight: h * 0.018,
                    transform: nil))
            context.fillPath()
            context.setFillColor(CGColor(gray: mine || dark ? 1 : 0.15, alpha: 0.75))
            for line in 0..<lines {
                let length = line == lines - 1 ? CGFloat.random(in: 0.3...0.9, using: &page) : 0.9
                context.fill(
                    CGRect(
                        x: x + w * 0.04, y: y + h * (0.016 + 0.022 * CGFloat(lines - 1 - line)), width: (bubble.width - w * 0.08) * length,
                        height: h * 0.009))
            }
            y += bubble.height + .random(in: 0.01...0.03, using: &page) * h
        }
        // The app's bars: input field and tabs below, title above, the status bar on top.
        context.setFillColor(CGColor(gray: dark ? 0.14 : 0.93, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: w, height: h * 0.1))
        context.setFillColor(color(hue, 0.6, dark ? 0.35 : 0.85))
        context.fill(CGRect(x: 0, y: h * 0.86, width: w, height: h * 0.14))
        context.setFillColor(CGColor(gray: 1, alpha: 0.9))
        context.fill(CGRect(x: w * 0.3, y: h * 0.91, width: w * 0.4, height: h * 0.018))
        context.fill(CGRect(x: w * 0.06, y: h * 0.975, width: w * .random(in: 0.1...0.14, using: &shot), height: h * 0.012))  // the clock
        return context.makeImage()
    }

    /// −1 (cool) … 1 (warm): how a shot's white balance drifted. The learning measurement's made-up user prefers warm.
    static func warmth(of id: String) -> Double {
        var random = SplitMix(seed: seed(original(of: id) + "/warmth"))
        return .random(in: -1...1, using: &random)
    }

    /// Drawn soft, as if shaken: never the first shot of a moment or a bracket, one in five of the others.
    static func isBlurred(_ id: String) -> Bool {
        let id = original(of: id)
        var shot = SplitMix(seed: seed(id))
        return !id.hasSuffix("-0") && !id.hasPrefix("bracket-") && shot.next() % 5 == 0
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
