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
                "smile", "recency", "document",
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

    /// A laugh or a big pose that clearly outdoes the best is suggested as an extra keep, unless it's blurrier.
    @Test func aClearlyLivelierShotIsTheFunPick() {
        func shot(_ id: String, sharpness: Float = 5, expression: Float) -> (asset: PhotoAsset, signals: QualitySignals) {
            var s = signals(sharpness: sharpness, faceSharpness: 6, eyes: 0.3, faces: 1)
            s.expression = expression
            return (asset(id, at: 0), s)
        }
        let weights = Preferences().weights
        let ranked = Ranker.rank(
            [shot("calm", sharpness: 5.5, expression: 0.1), shot("laugh", expression: 0.9), shot("grin", expression: 0.6)], weights: weights)
        #expect(ranked[0].id == "calm" && ranked.filter(\.isFun).map(\.id) == ["laugh"])
        let blurry = Ranker.rank([shot("calm", sharpness: 5.5, expression: 0.1), shot("laugh", sharpness: 4, expression: 0.9)], weights: weights)
        let alike = Ranker.rank([shot("calm", sharpness: 5.5, expression: 0.5), shot("laugh", expression: 0.7)], weights: weights)
        #expect(!blurry.contains(where: \.isFun) && !alike.contains(where: \.isFun))
    }

    /// "Sharper" and "Sharper face" say the same: only the stronger is named, and the next family gets the room.
    @Test func oneReasonPerFamily() {
        var crisp = signals(sharpness: 6, faceSharpness: 6, eyes: 0.3, faces: 1)
        crisp.exposure = 0.95
        let soft = signals(sharpness: 3, faceSharpness: 3, eyes: 0.3, faces: 1)
        let ranked = Ranker.rank([(asset("crisp", at: 0), crisp), (asset("soft", at: 1), soft)], weights: Preferences().weights)
        #expect(ranked[0].reasons == [Reason(signal: .faceSharpness, kind: .strength), Reason(signal: .exposure, kind: .strength)])
    }

    /// A signal the user's choices switched off didn't decide anything, so it isn't named.
    @Test func signalsThatDontCountAreNotNamed() {
        var vivid = signals()
        vivid.colorfulness = 0.4
        var weights = Preferences().weights
        let members = [(asset: asset("vivid", at: 0), signals: vivid), (asset: asset("dull", at: 1), signals: signals())]
        #expect(Ranker.rank(members, weights: weights)[0].reasons.map(\.signal) == [.colorfulness])
        weights[Signal.colorfulness.rawValue] = 0
        #expect(Ranker.rank(members, weights: weights).allSatisfy { $0.reasons.isEmpty })
    }

    /// The fun shot laughs: "Fewer smiles" would contradict its chip.
    @Test func theFunShotIsNotCalledLessSmiling() {
        var calm = signals(sharpness: 5.5, faceSharpness: 6, eyes: 0.3, faces: 1)
        (calm.smile, calm.expression) = (0.9, 0.1)
        var laugh = signals(faceSharpness: 6, eyes: 0.3, faces: 1)
        (laugh.smile, laugh.expression) = (0.2, 0.9)
        let ranked = Ranker.rank([(asset("calm", at: 0), calm), (asset("laugh", at: 1), laugh)], weights: Preferences().weights)
        #expect(ranked[1].isFun && !ranked[1].reasons.contains { $0.signal == .smile })
    }

    /// A third photo first says what is wrong with it in particular, not what the best already says it has.
    @Test func ownWeaknessesComeBeforeTheBestsMirror() {
        var best = signals(eyes: 0.3, faces: 1)
        best.exposure = 0.95
        var runnerUp = signals(eyes: 0.1, faces: 1)
        runnerUp.exposure = 0.95
        var third = signals(eyes: 0.1, faces: 1)
        third.exposure = 0.4
        let ranked = Ranker.rank(
            [(asset("a", at: 0), best), (asset("b", at: 1), runnerUp), (asset("c", at: 2), third)], weights: Preferences().weights)
        #expect(ranked.map(\.id) == ["a", "b", "c"])
        #expect(ranked[0].reasons.map(\.signal) == [.eyesOpen])
        #expect(ranked[2].reasons.map(\.signal) == [.exposure, .eyesOpen])
    }

    /// When the personal style puts another photo first, both say so first.
    @Test func aDecidingStyleIsNamedFirst() {
        var mine = signals(sharpness: 4.6)
        mine.style = 3
        var sharper = signals(sharpness: 5)
        sharper.style = -3
        var weights = Preferences().weights
        weights[Signal.style.rawValue] = 1
        let ranked = Ranker.rank([(asset("mine", at: 0), mine), (asset("sharper", at: 1), sharper)], weights: weights)
        #expect(ranked.map(\.id) == ["mine", "sharper"])
        #expect(ranked[0].reasons.first == Reason(signal: .style, kind: .strength))
        #expect(ranked[1].reasons.first == Reason(signal: .style, kind: .weakness))
    }

    /// A copy is judged by which file is the original, a screenshot by when it was taken; neither by its looks.
    @Test func copiesAndScreenshotsRankByWhatMattersThere() {
        let weights = Preferences().weights
        var crisp = signals(sharpness: 6)
        crisp.exposure = 0.95
        let copies = Ranker.rank(
            [(asset("small", at: 0, pixels: 1600), crisp), (asset("original", at: 0, pixels: 4000), signals())],
            weights: GroupKind.copy.weights(learned: weights))
        #expect(copies.map(\.id) == ["original", "small"] && copies[0].reasons == [Reason(signal: .resolution, kind: .strength)])

        let screens = Ranker.rank(
            [(asset("complete", at: 30, screenshot: true), signals()), (asset("loading", at: 0, screenshot: true), crisp)],
            weights: GroupKind.screenshot.weights(learned: weights))
        #expect(screens.map(\.id) == ["complete", "loading"] && screens[1].reasons == [Reason(signal: .recency, kind: .weakness)])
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
