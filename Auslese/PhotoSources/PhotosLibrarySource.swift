//
//  PhotosLibrarySource.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import AppKit
import Photos
import Synchronization

/// The Apple Photos library, including iCloud Photos, via PhotoKit.
nonisolated struct PhotosLibrarySource: PhotoSource {
    func access() -> PhotoAccess { PhotoAccess(PHPhotoLibrary.authorizationStatus(for: .readWrite)) }

    func requestAccess() async -> PhotoAccess { PhotoAccess(await PHPhotoLibrary.requestAuthorization(for: .readWrite)) }

    @concurrent
    func collections() async -> [PhotoCollection] {
        let images = PHFetchOptions()
        images.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        var result: [PhotoCollection] = []
        for (type, isSmart) in [(PHAssetCollectionType.smartAlbum, true), (.album, false)] {
            PHAssetCollection.fetchAssetCollections(with: type, subtype: .any, options: nil).enumerateObjects { collection, _, _ in
                guard collection.assetCollectionSubtype != .smartAlbumUserLibrary else { return }  // same as "All Photos"
                let count = PHAsset.fetchAssets(in: collection, options: images).count
                guard count > 0 else { return }
                result.append(
                    PhotoCollection(
                        id: collection.localIdentifier, title: collection.localizedTitle ?? String(localized: .albumUntitled),
                        isSmart: isSmart, count: count, symbol: Self.symbol(for: collection.assetCollectionSubtype)))
            }
        }
        return result
    }

    private static func symbol(for subtype: PHAssetCollectionSubtype) -> String {
        switch subtype {
        case .smartAlbumFavorites: "heart"
        case .smartAlbumSelfPortraits: "person.crop.square"
        case .smartAlbumScreenshots: "camera.viewfinder"
        case .smartAlbumBursts: "square.stack.3d.down.right"
        case .smartAlbumPanoramas: "pano"
        case .smartAlbumDepthEffect: "cube"
        case .smartAlbumLivePhotos: "livephoto"
        case .smartAlbumRecentlyAdded: "clock"
        case .smartAlbumLongExposures: "camera.aperture"
        case .smartAlbumRAW: "camera"
        case .albumCloudShared: "person.2"
        default: "rectangle.stack"
        }
    }

    @concurrent
    func assets(in scope: ScanScope) async -> [PhotoAsset] {
        let options = PHFetchOptions()
        options.includeAllBurstAssets = true
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        var predicates = [NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)]
        if let start = scope.start { predicates.append(NSPredicate(format: "creationDate >= %@", start as NSDate)) }
        if let end = scope.end { predicates.append(NSPredicate(format: "creationDate <= %@", end as NSDate)) }
        options.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)

        let fetch =
            if let id = scope.collectionID,
                let collection = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
            {
                PHAsset.fetchAssets(in: collection, options: options)
            } else {
                PHAsset.fetchAssets(with: options)
            }
        var result: [PhotoAsset] = []
        result.reserveCapacity(fetch.count)
        fetch.enumerateObjects { asset, _, _ in
            result.append(
                PhotoAsset(
                    id: asset.localIdentifier, creationDate: asset.creationDate, modificationDate: asset.modificationDate,
                    pixelWidth: asset.pixelWidth, pixelHeight: asset.pixelHeight, burstID: asset.burstIdentifier, isFavorite: asset.isFavorite,
                    isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot), isEdited: asset.hasAdjustments))
        }
        return result
    }

    @concurrent
    func image(for id: String, maxPixel: Int, allowNetwork: Bool, progress: (@Sendable (Double) -> Void)?) async -> ImageLoad {
        guard let asset = Self.fetch([id]).firstObject else { return .failed }
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat  // exactly one callback
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = allowNetwork
        if let progress { options.progressHandler = { value, _, _, _ in progress(value) } }

        // The cancel handler runs concurrently with the request; the lock orders "request started" and "cancelled".
        let request = Mutex<(id: PHImageRequestID?, cancelled: Bool)>((nil, false))
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let id = PHImageManager.default().requestImage(
                    for: asset, targetSize: CGSize(width: maxPixel, height: maxPixel), contentMode: .aspectFit, options: options
                ) { image, info in
                    // Exactly one call: the image, or the reason there is none (cancelling calls back too).
                    if let cgImage = image?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                        continuation.resume(returning: .image(cgImage))
                    } else if (info?[PHImageCancelledKey] as? Bool) == true {
                        continuation.resume(returning: .cancelled)
                    } else if (info?[PHImageResultIsInCloudKey] as? Bool) == true {
                        continuation.resume(returning: .inCloud)
                    } else {
                        Log.photos.debug("Image request failed: \(String(describing: info?[PHImageErrorKey]))")
                        continuation.resume(returning: .failed)
                    }
                }
                if request.withLock({
                    $0.id = id
                    return $0.cancelled
                }) {
                    PHImageManager.default().cancelImageRequest(id)
                }
            }
        } onCancel: {
            if let id = request.withLock({
                $0.cancelled = true
                return $0.id
            }) {
                PHImageManager.default().cancelImageRequest(id)
            }
        }
    }

    @concurrent
    func fileSizes(for ids: [String]) async -> [String: Int64] {
        var sizes: [String: Int64] = [:]
        Self.fetch(ids).enumerateObjects { asset, _, _ in
            // All resources count (original, edits, Live Photo video); a size Photos doesn't know yet counts as 0.
            sizes[asset.localIdentifier] = PHAssetResource.assetResources(for: asset).reduce(0) { $0 + Int64($1.dataSize ?? 0) }
        }
        return sizes
    }

    @concurrent
    func existing(_ ids: [String]) async -> Set<String> {
        var found = Set<String>()
        Self.fetch(ids).enumerateObjects { asset, _, _ in found.insert(asset.localIdentifier) }
        return found
    }

    /// Photos moves these to Recently Deleted (recoverable for 30 days) after its own confirmation.
    func remove(_ ids: [String]) async throws {
        let assets = Self.fetch(ids)
        guard assets.firstObject != nil else { return }
        try await Self.performChanges { PHAssetChangeRequest.deleteAssets(assets) }
    }

    func collect(_ ids: [String], inAlbum title: String) async throws {
        let assets = Self.fetch(ids)
        guard assets.firstObject != nil else { return }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title == %@", title)
        let album = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options).firstObject
        try await Self.performChanges {
            let request =
                album.flatMap { PHAssetCollectionChangeRequest(for: $0) }
                ?? PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
            request.addAssets(assets)
        }
    }

    func changes() -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let observer = ChangeObserver { continuation.yield() }
            PHPhotoLibrary.shared().register(observer)
            continuation.onTermination = { _ in PHPhotoLibrary.shared().unregisterChangeObserver(observer) }
        }
    }

    /// Photos asks the user first; declining there is a cancellation, not an error.
    private static func performChanges(_ changes: @escaping @Sendable () -> Void) async throws {
        do {
            try await PHPhotoLibrary.shared().performChanges(changes)
        } catch let error as PHPhotosError where error.code == .userCancelled {
            throw CancellationError()
        }
    }

    private static func fetch(_ ids: [String]) -> PHFetchResult<PHAsset> {
        let options = PHFetchOptions()
        options.includeAllBurstAssets = true
        return PHAsset.fetchAssets(withLocalIdentifiers: ids, options: options)
    }
}

nonisolated private final class ChangeObserver: NSObject, PHPhotoLibraryChangeObserver, Sendable {
    let onChange: @Sendable () -> Void
    init(_ onChange: @escaping @Sendable () -> Void) { self.onChange = onChange }
    func photoLibraryDidChange(_ changeInstance: PHChange) { onChange() }
}

nonisolated extension PhotoAccess {
    init(_ status: PHAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .limited: self = .limited
        case .authorized: self = .authorized
        default: self = .denied  // restricted (parental controls, MDM) can't be allowed from Auslese either
        }
    }
}
