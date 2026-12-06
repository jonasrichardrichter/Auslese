//
//  PhotoSource.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreGraphics

/// Where photos come from. Today: the Apple Photos library, including iCloud Photos.
/// A camera-import source can conform later without touching analysis, grouping or ranking.
nonisolated protocol PhotoSource: Sendable {
    /// Whether Auslese may read the library right now.
    func access() -> PhotoAccess
    /// Asks the user, the first time only; returns the answer.
    func requestAccess() async -> PhotoAccess
    func collections() async -> [PhotoCollection]
    func assets(in scope: ScanScope) async -> [PhotoAsset]
    /// An oriented image no larger than `maxPixel` on its long side.
    /// With `allowNetwork == false` this never downloads and returns `.inCloud` instead.
    /// Cancelling the calling task cancels the request and returns `.cancelled`.
    func image(for id: String, maxPixel: Int, allowNetwork: Bool, progress: (@Sendable (Double) -> Void)?) async -> ImageLoad
    func fileSizes(for ids: [String]) async -> [String: Int64]
    /// The given photos that still exist in the source, so caches can forget the rest.
    func existing(_ ids: [String]) async -> Set<String>
    /// Removes photos recoverably (Photos: Recently Deleted).
    /// Throws `CancellationError` when the user declines the source's own confirmation.
    func remove(_ ids: [String]) async throws
    /// Instead of removing: adds the photos to the album titled `title`, created the first time. Nothing is deleted.
    /// Throws `CancellationError` when the user declines the source's own confirmation.
    func collect(_ ids: [String], inAlbum title: String) async throws
    /// Fires whenever the underlying library changes; ends when the consumer stops listening.
    func changes() -> AsyncStream<Void>
}

nonisolated enum PhotoAccess: String, Sendable {
    case notDetermined, denied, limited, authorized
}

nonisolated enum ImageLoad: Sendable {
    case image(CGImage)
    case inCloud
    case failed
    /// The calling task was cancelled (a tile scrolled away, a scan stopped); not an error.
    case cancelled
}
