//
//  MisfireTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 06.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import Testing

@testable import Auslese

struct MisfireTests {
    let pocket = signals(brightness: 0.03, contrast: 0.01)

    @Test func blankAndBlurredFramesAreMisfires() {
        #expect(Misfire.reason(asset("p", at: 0), pocket, strictness: 0) == .almostBlack)
        #expect(Misfire.reason(asset("w", at: 0), signals(brightness: 0.97, contrast: 0.01), strictness: 0) == .almostWhite)
        #expect(Misfire.reason(asset("b", at: 0), signals(sharpness: 1, aesthetics: -0.9), strictness: 0) == .blurredThroughout)
        // A night sky with lights has contrast; a soft photo Vision likes is wanted.
        #expect(Misfire.reason(asset("n", at: 0), signals(brightness: 0.05, contrast: 0.1), strictness: 0) == nil)
        #expect(Misfire.reason(asset("f", at: 0), signals(sharpness: 1, aesthetics: 0.3), strictness: 0) == nil)
    }

    @Test func wantedPhotosNeverAreMisfires() {
        #expect(Misfire.reason(asset("p", at: 0, favorite: true), pocket, strictness: 0) == nil)
        #expect(Misfire.reason(asset("p", at: 0, edited: true), pocket, strictness: 0) == nil)
        #expect(Misfire.reason(asset("p", at: 0, screenshot: true), pocket, strictness: 0) == nil)
        #expect(Misfire.reason(asset("p", at: 0), signals(faces: 1, brightness: 0.03, contrast: 0.01), strictness: 0) == nil)
        #expect(Misfire.reason(asset("p", at: 0), signals(sharpness: 1, aesthetics: -0.9, utility: true), strictness: 0) == nil)
    }

    @Test func keptMisfiresMakeTheLimitsStricter() {
        var preferences = Preferences()
        preferences.learn(misfires: [true, false, false])
        #expect(preferences.misfireStrictness > 0)
        let dim = signals(brightness: 0.07, contrast: 0.01)
        #expect(Misfire.reason(asset("d", at: 0), dim, strictness: 0) == .almostBlack)
        #expect(Misfire.reason(asset("d", at: 0), dim, strictness: preferences.misfireStrictness) == nil)
        #expect(Misfire.reason(asset("d", at: 0), signals(brightness: 0, contrast: 0), strictness: 1) == nil)
        preferences.learn(misfires: [false, false])
        #expect(preferences.misfireStrictness < 0.15)  // deleting them all eases back
    }

    /// Two pocket shots days apart look the same but join nothing; a blurred single shot is a misfire, a blurred
    /// shot of a burst stays with its burst.
    @Test func misfiresComePerDayAndBlankFramesJoinNothing() async {
        let noon = 12 * 3600.0
        let day = 86400.0
        let photos: [(PhotoAsset, [Float], QualitySignals)] = [
            (asset("pocket", at: noon), featurePrint(3), pocket),
            (asset("soft", at: noon + 600), featurePrint(5), signals(sharpness: 1, aesthetics: -0.9)),
            (asset("burst sharp", at: noon + 1800, burst: "B"), featurePrint(0), signals()),
            (asset("burst soft", at: noon + 1800.3, burst: "B"), featurePrint(0, tilt: 0.3), signals(sharpness: 1, aesthetics: -0.9)),
            (asset("pocket again", at: noon + day), featurePrint(3), pocket),
            (asset("pocket kept", at: noon + day + 60), featurePrint(3), pocket),
        ]
        let assets = Dictionary(uniqueKeysWithValues: photos.map { ($0.0.id, $0.0) })
        let analyses = Dictionary(uniqueKeysWithValues: photos.map { ($0.0.id, PhotoAnalysis(featurePrint: $0.1, signals: $0.2)) })
        let (groups, _) = await Grouper.rankedGroups(
            assets: assets, analyses: analyses, mode: .balanced, bias: 0, weights: Preferences().weights, settled: ["pocket kept"],
            memo: .init(), style: nil, misfires: 0)
        #expect(groups.map(\.kind) == [.misfire, .burst, .misfire])  // newest first
        #expect(groups.map { $0.photos.map(\.id) } == [["pocket again"], ["burst sharp", "burst soft"], ["pocket", "soft"]])
        #expect(
            groups[2].photos.map(\.reasons) == [
                [Reason(signal: .exposure, kind: .almostBlack)], [Reason(signal: .sharpness, kind: .blurredThroughout)],
            ])
        #expect(groups[2].photos.allSatisfy { $0.standing == .misfire } && !groups[2].isCloseCall)

        let (off, _) = await Grouper.rankedGroups(
            assets: assets, analyses: analyses, mode: .balanced, bias: 0, weights: Preferences().weights, settled: [], memo: .init(), style: nil)
        #expect(off.map(\.kind) == [.burst, .copy])  // without the search, the pocket shots are copies of each other
    }
}
