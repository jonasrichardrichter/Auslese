//
//  PreviewSource.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreGraphics
import Foundation

/// Synthetic photos for SwiftUI previews: drawn on the fly, no Photos access, nothing on disk.
nonisolated struct PreviewSource: PhotoSource {
    /// Nine photos in three groups, with mixed aspect ratios; then a photo and its half-size copy at the same
    /// time, two screenshots, a page shot twice, an exposure bracket and two misfires.
    static let assets: [PhotoAsset] = (0..<20).map { index in
        let (width, height) =
            switch index {
            case 10: (2016, 1512)
            case 11, 12: (1179, 2556)
            case 13, 14: (3024, 4032)
            case 15...19: (4032, 3024)
            default: [(4032, 3024), (3024, 4032), (4032, 2268)][index % 3]
            }
        return PhotoAsset(
            id: "preview-\(index)", creationDate: Date(timeIntervalSinceReferenceDate: 820_000_000 - Double(index == 10 ? 9 : index) * 4000),
            modificationDate: nil, pixelWidth: width, pixelHeight: height, burstID: nil, isFavorite: index == 4, isScreenshot: index >= 11)
    }

    static let groups: [PhotoGroup] = [
        PhotoGroup(
            id: "preview-0", kind: .burst, date: assets[0].creationDate,
            photos: [
                RankedPhoto(
                    id: "preview-0", score: 3, standing: .best,
                    reasons: [
                        Reason(signal: .eyesOpen, kind: .strength),
                        Reason(signal: .faceSharpness, kind: .strength),
                    ]),
                RankedPhoto(id: "preview-3", score: 2.7, standing: .good, reasons: []),
                RankedPhoto(
                    id: "preview-6", score: 1, standing: .weaker,
                    reasons: [
                        Reason(signal: .eyesOpen, kind: .eyesClosed),
                        Reason(signal: .sharpness, kind: .weakness),
                    ]),
            ]),
        PhotoGroup(
            id: "preview-1", kind: .similar, date: assets[1].creationDate,
            photos: [
                RankedPhoto(
                    id: "preview-1", score: 2, standing: .best,
                    reasons: [Reason(signal: .exposure, kind: .strength)]),
                RankedPhoto(
                    id: "preview-4", score: 1.2, standing: .weaker,
                    reasons: [Reason(signal: .exposure, kind: .weakness)], isFun: true),
                RankedPhoto(id: "preview-7", score: 1.1, standing: .weaker, reasons: []),
            ]),
        PhotoGroup(
            id: "preview-2", kind: .nearDuplicate, date: assets[2].creationDate,
            photos: [
                RankedPhoto(id: "preview-2", score: 1, standing: .best, reasons: []),
                RankedPhoto(id: "preview-5", score: 0.9, standing: .good, reasons: []),
            ]),
        PhotoGroup(
            id: "preview-9", kind: .copy, date: assets[9].creationDate,
            photos: [
                RankedPhoto(id: "preview-9", score: 1.5, standing: .best, reasons: [Reason(signal: .resolution, kind: .strength)]),
                RankedPhoto(id: "preview-10", score: 0, standing: .weaker, reasons: [Reason(signal: .resolution, kind: .weakness)]),
            ]),
        PhotoGroup(
            id: "preview-11", kind: .screenshot, date: assets[11].creationDate,
            photos: [
                RankedPhoto(id: "preview-11", score: 1, standing: .best, reasons: [Reason(signal: .recency, kind: .strength)]),
                RankedPhoto(id: "preview-12", score: 0, standing: .weaker, reasons: [Reason(signal: .recency, kind: .weakness)]),
            ]),
        PhotoGroup(
            id: "preview-13", kind: .document, date: assets[13].creationDate,
            photos: [
                RankedPhoto(id: "preview-13", score: 1.5, standing: .best, reasons: [Reason(signal: .document, kind: .strength)]),
                RankedPhoto(
                    id: "preview-14", score: 0.4, standing: .weaker,
                    reasons: [Reason(signal: .document, kind: .weakness), Reason(signal: .sharpness, kind: .weakness)]),
            ]),
        PhotoGroup(
            id: "preview-15", kind: .bracket, date: assets[15].creationDate,
            photos: [
                RankedPhoto(id: "preview-15", score: 2, standing: .best, reasons: [Reason(signal: .exposure, kind: .strength)]),
                RankedPhoto(id: "preview-17", score: 1.2, standing: .weaker, reasons: [Reason(signal: .exposure, kind: .weakness)]),
                RankedPhoto(id: "preview-16", score: 0.8, standing: .weaker, reasons: [Reason(signal: .exposure, kind: .weakness)]),
            ]),
        PhotoGroup(
            id: "preview-18", kind: .misfire, date: assets[18].creationDate,
            photos: [
                RankedPhoto(id: "preview-18", score: 0, standing: .misfire, reasons: [Reason(signal: .exposure, kind: .almostBlack)]),
                RankedPhoto(id: "preview-19", score: 0, standing: .misfire, reasons: [Reason(signal: .sharpness, kind: .blurredThroughout)]),
            ]),
    ]

    /// Photos drawn by `MockSource`: the page, the bracket and the misfires.
    private static let drawn = [
        "preview-13": "doc-1-1-0", "preview-14": "doc-1-1-2", "preview-15": "bracket-1-1-0", "preview-16": "bracket-1-1-1",
        "preview-17": "bracket-1-1-2", "preview-18": "miss-1-0-0", "preview-19": "miss-1-2-0",
    ]

    /// Made-up photos need no permission.
    func access() -> PhotoAccess { .authorized }

    func requestAccess() async -> PhotoAccess { .authorized }

    func collections() async -> [PhotoCollection] {
        [
            PhotoCollection(id: "favorites", title: "Favorites", isSmart: true, count: 214, symbol: "heart"),
            PhotoCollection(id: "bursts", title: "Bursts", isSmart: true, count: 37, symbol: "square.stack.3d.down.right"),
            PhotoCollection(id: "vacation", title: "Summer Vacation", isSmart: false, count: 1_284, symbol: "rectangle.stack"),
        ]
    }

    func assets(in scope: ScanScope) async -> [PhotoAsset] { Self.assets }

    @concurrent
    func image(for id: String, maxPixel: Int, allowNetwork: Bool, progress: (@Sendable (Double) -> Void)?) async -> ImageLoad {
        guard let asset = Self.assets.first(where: { $0.id == id }) else { return .failed }
        let scale = Double(min(maxPixel, 640)) / Double(max(asset.pixelWidth, asset.pixelHeight))
        let (width, height) = (Int(Double(asset.pixelWidth) * scale), Int(Double(asset.pixelHeight) * scale))
        // A copy looks like its original; the two screenshots show one chat.
        let image =
            if let mock = Self.drawn[id] {
                MockSource.draw(id: mock, width: width, height: height)
            } else if asset.isScreenshot {
                MockSource.drawScreen(id: "screen-1-1-\(id.suffix(1))", width: width, height: height)
            } else {
                Self.landscape(
                    width: width, height: height,
                    hue: Double((id == "preview-10" ? "preview-9" : id).unicodeScalars.reduce(0) { $0 + Int($1.value) } % 12) / 12)
            }
        return image.map(ImageLoad.image) ?? .failed
    }

    func fileSizes(for ids: [String]) async -> [String: Int64] {
        Dictionary(uniqueKeysWithValues: ids.map { ($0, 3_400_000) })
    }

    func existing(_ ids: [String]) async -> Set<String> { Set(ids) }

    func remove(_ ids: [String]) async throws {}

    func collect(_ ids: [String], inAlbum title: String) async throws {}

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
        let top = MockSource.color(hue, 0.45, 1)
        let bottom = MockSource.color(hue + 0.06, 0.75, 0.8)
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
}
