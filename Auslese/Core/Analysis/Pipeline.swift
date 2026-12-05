//
//  Pipeline.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import OSLog

/// Analyzes photos in the background with bounded concurrency and caches each result.
nonisolated enum Pipeline {
    enum Event: Sendable {
        case analyzed(String, PhotoAnalysis)
        case inCloud(PhotoAsset)
        case downloading(String, Double)
        case failed(String)
    }

    static let width = max(2, min(8, ProcessInfo.processInfo.activeProcessorCount / 2))

    /// Cancelling the consumer stops the work.
    static func run(_ assets: [PhotoAsset], source: any PhotoSource, store: Store, allowNetwork: Bool) -> AsyncStream<Event> {
        AsyncStream { continuation in
            let task = Task(priority: .utility) {
                @Sendable func process(_ asset: PhotoAsset) async {
                    guard !Task.isCancelled else { return }
                    let id = asset.id
                    let report: @Sendable (Double) -> Void = { value in continuation.yield(.downloading(id, value)) }
                    let progress = allowNetwork ? report : nil
                    let loading = Log.signposter.beginInterval("Image")
                    let load = await source.image(for: asset.id, maxPixel: Analyzer.maxPixel, allowNetwork: allowNetwork, progress: progress)
                    Log.signposter.endInterval("Image", loading)
                    switch load {
                    case .image(let image):
                        let analyzing = Log.signposter.beginInterval("Analyze")
                        let analysis = try? await Analyzer.analyze(image)
                        Log.signposter.endInterval("Analyze", analyzing)
                        if let analysis {
                            await store.save(analysis, id: asset.id, version: asset.version)
                            continuation.yield(.analyzed(asset.id, analysis))
                        } else {
                            continuation.yield(.failed(asset.id))
                        }
                    case .inCloud:
                        continuation.yield(.inCloud(asset))
                    case .failed:
                        continuation.yield(.failed(asset.id))
                    case .cancelled:
                        break
                    }
                }

                await withTaskGroup(of: Void.self) { group in
                    var pending = assets.makeIterator()
                    for _ in 0..<width { if let asset = pending.next() { group.addTask { await process(asset) } } }
                    while await group.next() != nil {
                        if Task.isCancelled {
                            group.cancelAll()
                            break
                        }
                        if let asset = pending.next() { group.addTask { await process(asset) } }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
