//
//  PreviewSource.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

#if DEBUG
    import CoreGraphics
    import Foundation

    /// Synthetic photos for SwiftUI previews: drawn on the fly, no Photos access, nothing on disk.
    nonisolated struct PreviewSource: PhotoSource {
        /// Nine photos in three groups, with mixed aspect ratios.
        static let assets: [PhotoAsset] = (0..<9).map { index in
            let (width, height) = [(4032, 3024), (3024, 4032), (4032, 2268)][index % 3]
            return PhotoAsset(
                id: "preview-\(index)", creationDate: Date(timeIntervalSinceReferenceDate: 820_000_000 - Double(index) * 4000),
                modificationDate: nil, pixelWidth: width, pixelHeight: height, burstID: nil, isFavorite: index == 4)
        }

        static let groups: [PhotoGroup] = [
            PhotoGroup(
                id: "preview-0", kind: .burst, date: assets[0].creationDate,
                photos: [
                    RankedPhoto(
                        id: "preview-0", score: 3, standing: .best,
                        reasons: [
                            Reason(signal: .eyesOpen, text: String(localized: Signal.eyesOpen.strength)),
                            Reason(signal: .faceSharpness, text: String(localized: Signal.faceSharpness.strength)),
                        ]),
                    RankedPhoto(id: "preview-3", score: 2.7, standing: .good, reasons: []),
                    RankedPhoto(
                        id: "preview-6", score: 1, standing: .weaker,
                        reasons: [
                            Reason(signal: .eyesOpen, text: String(localized: .reasonEyesClosed)),
                            Reason(signal: .sharpness, text: Signal.sharpness.weakness.map { String(localized: $0) } ?? ""),
                        ]),
                ]),
            PhotoGroup(
                id: "preview-1", kind: .similar, date: assets[1].creationDate,
                photos: [
                    RankedPhoto(
                        id: "preview-1", score: 2, standing: .best,
                        reasons: [Reason(signal: .exposure, text: String(localized: Signal.exposure.strength))]),
                    RankedPhoto(
                        id: "preview-4", score: 1.2, standing: .weaker,
                        reasons: [Reason(signal: .exposure, text: Signal.exposure.weakness.map { String(localized: $0) } ?? "")]),
                    RankedPhoto(id: "preview-7", score: 1.1, standing: .weaker, reasons: []),
                ]),
            PhotoGroup(
                id: "preview-2", kind: .nearDuplicate, date: assets[2].creationDate,
                photos: [
                    RankedPhoto(id: "preview-2", score: 1, standing: .best, reasons: []),
                    RankedPhoto(id: "preview-5", score: 0.9, standing: .good, reasons: []),
                ]),
        ]

        func collections() async -> [PhotoCollection] {
            [
                PhotoCollection(id: "favorites", title: "Favorites", isSmart: true, count: 214, symbol: "heart"),
                PhotoCollection(id: "bursts", title: "Bursts", isSmart: true, count: 37, symbol: "square.stack.3d.down.right"),
                PhotoCollection(id: "vacation", title: "Summer Vacation", isSmart: false, count: 1_284, symbol: "rectangle.stack"),
            ]
        }

        func assets(in scope: ScanScope) async -> [PhotoAsset] { Self.assets }

        func image(for id: String, maxPixel: Int, allowNetwork: Bool, progress: (@Sendable (Double) -> Void)?) async -> ImageLoad {
            guard let asset = Self.assets.first(where: { $0.id == id }) else { return .failed }
            let scale = Double(min(maxPixel, 640)) / Double(max(asset.pixelWidth, asset.pixelHeight))
            return Self.landscape(
                width: Int(Double(asset.pixelWidth) * scale), height: Int(Double(asset.pixelHeight) * scale),
                hue: Double(id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 12) / 12
            )
            .map(ImageLoad.image) ?? .failed
        }

        func fileSizes(for ids: [String]) async -> [String: Int64] {
            Dictionary(uniqueKeysWithValues: ids.map { ($0, 3_400_000) })
        }

        func existing(_ ids: [String]) async -> Set<String> { Set(ids) }

        func remove(_ ids: [String]) async throws {}

        func changes() -> AsyncStream<Void> { AsyncStream { _ in } }

        /// A sky gradient over dark hills, like the onboarding's mock photos.
        static func landscape(width: Int, height: Int, hue: Double) -> CGImage? {
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            guard
                let context = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { return nil }
            let (w, h) = (CGFloat(width), CGFloat(height))
            let top = color(hue: hue, saturation: 0.45, brightness: 1)
            let bottom = color(hue: (hue + 0.06).truncatingRemainder(dividingBy: 1), saturation: 0.75, brightness: 0.8)
            if let gradient = CGGradient(colorsSpace: space, colors: [bottom, top] as CFArray, locations: [0, 1]) {
                context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: h), options: [])
            }
            context.setFillColor(CGColor(gray: 1, alpha: 0.85))
            context.fillEllipse(in: CGRect(x: w * 0.72, y: h * 0.68, width: w * 0.12, height: w * 0.12))
            context.setFillColor(CGColor(gray: 0, alpha: 0.25))
            context.addLines(between: [
                CGPoint(x: 0, y: 0), CGPoint(x: 0, y: h * 0.2), CGPoint(x: w * 0.32, y: h * 0.38),
                CGPoint(x: w * 0.58, y: h * 0.18), CGPoint(x: w * 0.74, y: h * 0.26), CGPoint(x: w, y: h * 0.1), CGPoint(x: w, y: 0),
            ])
            context.fillPath()
            return context.makeImage()
        }

        /// HSB to sRGB; CoreGraphics has no HSB initializer.
        private static func color(hue: Double, saturation: Double, brightness: Double) -> CGColor {
            let sector = hue * 6 - (hue * 6).rounded(.down)
            let (v, p) = (brightness, brightness * (1 - saturation))
            let (q, t) = (brightness * (1 - sector * saturation), brightness * (1 - (1 - sector) * saturation))
            let (r, g, b) = [(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)][Int(hue * 6) % 6]
            return CGColor(srgbRed: r, green: g, blue: b, alpha: 1)
        }
    }
#endif
