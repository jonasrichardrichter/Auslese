//
//  MockSourceTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreGraphics
import Foundation
import Testing

@testable import Auslese

/// The mock library is stable, honors scopes and forgets what was removed.
struct MockSourceTests {
    @Test func sameSeedSameLibraryWithKnownMoments() {
        let source = MockSource(count: 300)
        #expect(source.assets.count == 300)
        #expect(Set(source.assets.map(\.id)).count == 300)
        #expect(source.assets.map(\.id) == MockSource(count: 300).assets.map(\.id))
        #expect(MockSource.moment(of: "mock-3-12-4") == "mock-3-12")
        let dates = source.assets.compactMap(\.creationDate)
        #expect(dates == dates.sorted(by: >))  // newest first, like Photos
    }

    @Test func scopesAlbumsAndRemoval() async throws {
        let source = MockSource(count: 300)
        let album = try #require(await source.collections().first)
        let inAlbum = await source.assets(in: ScanScope(collectionID: album.id))
        #expect(!inAlbum.isEmpty && inAlbum.count == album.count && inAlbum.count < 300)

        let start = try #require(source.assets[49].creationDate)
        #expect(await source.assets(in: ScanScope(start: start)).count == 50)

        let gone = Array(source.assets.prefix(3).map(\.id))
        try await source.remove(gone)
        #expect(await source.existing(source.assets.prefix(5).map(\.id)).count == 2)
        #expect(await source.assets(in: ScanScope()).count == 297)
    }

    @Test func drawsEveryShotDifferently() async throws {
        let source = MockSource(count: 20)
        let load = await source.image(for: source.assets[0].id, maxPixel: 512, allowNetwork: false, progress: nil)
        guard case .image(let image) = load else {
            Issue.record("No image")
            return
        }
        #expect(max(image.width, image.height) == 512)
        let a = MockSource.draw(id: "mock-1-2-0", width: 64, height: 48)?.dataProvider?.data as Data?
        let b = MockSource.draw(id: "mock-1-2-1", width: 64, height: 48)?.dataProvider?.data as Data?
        #expect(a != nil && a != b)
        #expect(a == MockSource.draw(id: "mock-1-2-0", width: 64, height: 48)?.dataProvider?.data as Data?)
    }
}
