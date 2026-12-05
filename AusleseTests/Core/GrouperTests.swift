//
//  GrouperTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import Testing

@testable import Auslese

struct GrouperTests {
    @Test func linksSimilarShotsAndSeparatesOthers() {
        let items = [
            Grouper.Item(asset: asset("a", at: 0), print: featurePrint(0), faces: 0),
            Grouper.Item(asset: asset("b", at: 5), print: featurePrint(0, tilt: 0.1), faces: 0),  // distance ≈ 0.1
            Grouper.Item(asset: asset("c", at: 10), print: featurePrint(3), faces: 0),  // different scene
            Grouper.Item(asset: asset("d", at: 5000), print: featurePrint(0), faces: 0),  // same scene, far later
        ]
        let clusters = Grouper.cluster(items, mode: .balanced)
        #expect(clusters.count == 1)
        #expect(Set(clusters[0].ids) == ["a", "b"])
        #expect(clusters[0].kind == .nearDuplicate)
        #expect(Grouper.cluster(items, mode: .aggressive).first.map { Set($0.ids) } == ["a", "b", "d"])
    }

    @Test func burstsAlwaysGroupAndStrictStaysTight() {
        let items = [
            Grouper.Item(asset: asset("a", at: 0, burst: "B"), print: featurePrint(0), faces: 0),
            Grouper.Item(asset: asset("b", at: 1, burst: "B"), print: featurePrint(5), faces: 0),
            Grouper.Item(asset: asset("c", at: 10), print: featurePrint(0, tilt: 0.45), faces: 0),  // distance ≈ 0.45
        ]
        let strict = Grouper.cluster(items, mode: .strict)
        #expect(strict.count == 1 && Set(strict[0].ids) == ["a", "b"] && strict[0].kind == .burst)
        #expect(Grouper.cluster(items, mode: .balanced).first?.ids.count == 3)
    }

    @Test func blurryFrameFromTheSameMomentJoins() {
        let sharp = Grouper.Item(asset: asset("sharp", at: 0), print: featurePrint(0), faces: 0)
        let shaky = Grouper.Item(asset: asset("shaky", at: 1), print: featurePrint(0, tilt: 0.45), faces: 0)
        let later = Grouper.Item(asset: asset("later", at: 1), print: featurePrint(0, tilt: 0.45), faces: 0)
        #expect(Grouper.cluster([sharp, shaky], mode: .strict).count == 1)
        #expect(Grouper.cluster([sharp, Grouper.Item(asset: asset("later", at: 30), print: later.print, faces: 0)], mode: .strict).isEmpty)
    }

    @Test func samePeopleGetMoreRoom() {
        let a = Grouper.Item(asset: asset("a", at: 0), print: featurePrint(0), faces: 2)
        let b = Grouper.Item(asset: asset("b", at: 30), print: featurePrint(0, tilt: 0.38), faces: 2)  // ≈ 0.38 > strict 0.35
        #expect(Grouper.cluster([a, b], mode: .strict).count == 1)
        let c = Grouper.Item(asset: asset("c", at: 30), print: featurePrint(0, tilt: 0.38), faces: 1)
        #expect(Grouper.cluster([a, c], mode: .strict).isEmpty)
    }
}
