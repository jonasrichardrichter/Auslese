//
//  RankerTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import Testing

@testable import Auslese

struct RankerTests {
    @Test func prefersSharpFaceWithOpenEyesAndExplainsWhy() {
        let members = [
            (asset: asset("blink", at: 0), signals: signals(faceSharpness: 6, eyes: 0.1, faces: 1)),
            (asset: asset("good", at: 1), signals: signals(faceSharpness: 6.2, eyes: 0.3, faces: 1)),
            (asset: asset("soft", at: 2), signals: signals(sharpness: 3.5, faceSharpness: 4, eyes: 0.3, faces: 1)),
        ]
        let ranked = Ranker.rank(members, weights: Preferences().weights)
        #expect(ranked.map(\.id) == ["good", "blink", "soft"] || ranked.map(\.id) == ["good", "soft", "blink"])
        #expect(ranked[0].standing == .best)
        #expect(!ranked[0].reasons.isEmpty)
        #expect(ranked.first { $0.id == "blink" }?.reasons.contains(Reason(signal: .eyesOpen, kind: .eyesClosed)) == true)
        #expect(ranked.first { $0.id == "soft" }?.reasons.contains(Reason(signal: .faceSharpness, kind: .weakness)) == true)
    }

    /// Learned weights and stored examples are indexed by this order.
    @Test func signalOrderNeverChanges() {
        #expect(
            Signal.allCases.map { "\($0)" } == [
                "sharpness", "faceSharpness", "faceQuality", "eyesOpen", "exposure", "aesthetics", "lensClean", "resolution", "favorite",
                "contrast", "colorfulness", "horizon", "framing", "othersEyesOpen", "othersFaceQuality", "style",
            ])
    }

    @Test func aHorizonFoundInOnlyOnePhotoDecidesNothing() {
        var (straight, crooked) = (signals(), signals())
        crooked.horizonTilt = 6
        let oneFound = [(asset: asset("a", at: 0), signals: straight), (asset: asset("b", at: 1), signals: crooked)]
        #expect(Ranker.features(oneFound).allSatisfy { $0[Signal.horizon.rawValue] == 0.5 })

        straight.horizonTilt = 0.5
        let bothFound = [(asset: asset("a", at: 0), signals: straight), (asset: asset("b", at: 1), signals: crooked)]
        let ranked = Ranker.rank(bothFound, weights: Preferences().weights)
        #expect(ranked.map(\.id) == ["a", "b"] && ranked[1].reasons == [Reason(signal: .horizon, kind: .weakness)])
    }

    @Test func tinyDifferencesProduceNoReasons() {
        let members = [
            (asset: asset("a", at: 0), signals: signals(sharpness: 5.0)),
            (asset: asset("b", at: 1), signals: signals(sharpness: 5.05)),
        ]
        let ranked = Ranker.rank(members, weights: Preferences().weights)
        #expect(ranked.allSatisfy { $0.reasons.isEmpty })
        #expect(ranked[1].standing == .good)
    }
}
