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
            Grouper.Item(asset: asset("d", at: 5000), print: featurePrint(0, tilt: 0.4), faces: 0),  // same scene, far later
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

    @Test func copiesLinkAcrossTheWholeTimeline() {
        let year: TimeInterval = 365 * 24 * 3600
        // More than one tile of photos, so pairs across tiles are found too. The filler repeats 8 looks far from
        // the original's, so it groups among itself.
        var items = (0..<700).map {
            Grouper.Item(asset: asset("other\($0)", at: Double($0) * 7200), print: featurePrint($0 % 8, tilt: 0.7), faces: 0)
        }
        items[3] = Grouper.Item(asset: asset("original", at: 0), print: featurePrint(2), faces: 0)
        items[650] = Grouper.Item(asset: asset("export", at: 3 * year), print: featurePrint(2, tilt: 0.15), faces: 0)
        items[651] = Grouper.Item(asset: asset("retake", at: 3 * year + 3600), print: featurePrint(2, tilt: -0.3), faces: 0)  // not a copy
        var copies = Grouper.Copies()
        copies.update(with: Array(items.prefix(600)))
        copies.update(with: items)  // only the last 100 are new
        var all = Grouper.Copies()
        all.update(with: items)
        #expect(copies.pairs == all.pairs && copies.pairs.contains(Grouper.Copies.Pair("original", "export")))

        let clusters = Grouper.cluster(items, mode: .strict, copies: copies.pairs)
        let original = clusters.filter { $0.ids.contains("original") }
        #expect(original.count == 1 && Set(original[0].ids) == ["original", "export"] && original[0].kind == .copy)
        #expect(Grouper.cluster(items, mode: .strict).allSatisfy { !$0.ids.contains("original") })  // time alone never links them
    }

    /// Two chats of one app look alike at 128 px: screenshots join only a near-copy of the same screen, taken soon
    /// after, and never a photo, except as a copy of it.
    @Test func screenshotsGroupOnlyWithTheSameScreen() {
        func shot(_ id: String, at seconds: TimeInterval, tilt: Float) -> Grouper.Item {
            Grouper.Item(asset: asset(id, at: seconds, screenshot: true), print: featurePrint(0, tilt: tilt), faces: 0)
        }
        let photo = Grouper.Item(asset: asset("photo", at: 0), print: featurePrint(0), faces: 0)
        let again = shot("again", at: 5, tilt: 0.05)
        let otherChat = shot("other chat", at: 10, tilt: 0.3)
        let muchLater = shot("much later", at: 600, tilt: 0.05)
        let clusters = Grouper.cluster([photo, shot("first", at: 1, tilt: 0), again, otherChat, muchLater], mode: .aggressive)
        #expect(clusters.map { Set($0.ids) } == [["first", "again"]] && clusters[0].kind == .screenshot)

        let ofThePhoto = shot("of the photo", at: 7200, tilt: 0.1)
        let copies: Set<Grouper.Copies.Pair> = [.init("photo", "of the photo"), .init("first", "much later")]
        let found = Grouper.cluster([photo, ofThePhoto, shot("first", at: 1, tilt: 0), muchLater], mode: .strict, copies: copies)
        #expect(found.map { Set($0.ids) } == [["photo", "of the photo"]] && found[0].kind == .copy)
    }

    /// A camera's continuous shooting has no burst id, but is a series all the same.
    @Test func quickShotsAreASeriesAndCopiesAreCopies() {
        let quick = (0..<3).map {
            Grouper.Item(asset: asset("q\($0)", at: Double($0) * 0.3), print: featurePrint(0, tilt: Float($0) * 0.05), faces: 0)
        }
        #expect(Grouper.kind(of: quick) == .burst)
        #expect(Grouper.kind(of: Array(quick.prefix(2))) == .nearDuplicate)
        let sameTime = [
            Grouper.Item(asset: asset("original", at: 10, pixels: 4000), print: featurePrint(0), faces: 0),
            Grouper.Item(asset: asset("sent back", at: 10, pixels: 1600), print: featurePrint(0, tilt: 0.05), faces: 0),
        ]
        #expect(Grouper.kind(of: sameTime) == .copy)
    }

    @Test func documentsAndBracketsAreKindsOfTheirOwn() {
        func shot(_ id: String, at seconds: Double, _ signals: QualitySignals) -> Grouper.Item {
            Grouper.Item(asset: asset(id, at: seconds), print: featurePrint(0, tilt: Float(seconds) * 0.01), faces: 0, signals: signals)
        }
        let pages = [shot("page", at: 0, signals(utility: true, document: 0.6)), shot("again", at: 4, signals(utility: true, document: 0.4))]
        #expect(Grouper.kind(of: pages) == .document)
        // A picture frame on a wall is no document: Vision doesn't call the shot a utility one.
        let frames = [shot("frame", at: 0, signals(document: 0.6)), shot("again", at: 4, signals(document: 0.4))]
        #expect(Grouper.kind(of: frames) == .nearDuplicate)

        let bracket = [0.5, 0.3, 0.7].enumerated().map { shot("b\($0)", at: Double($0) * 0.5, signals(brightness: $1)) }
        #expect(Grouper.kind(of: bracket) == .bracket)
        // A series keeps its exposure.
        let series = [0.5, 0.52, 0.49].enumerated().map { shot("s\($0)", at: Double($0) * 0.5, signals(brightness: $1)) }
        #expect(Grouper.kind(of: series) == .burst)
    }

    /// A contract shot page by page looks the same page after page: only what the pages say keeps them apart.
    @Test func pagesGroupOnlyWhenTheySayTheSame() {
        func page(_ id: String, at seconds: Double, _ text: String) -> Grouper.Item {
            var read = signals(utility: true, document: 0.6)
            read.words = Analyzer.words([text])
            return Grouper.Item(asset: asset(id, at: seconds), print: featurePrint(0, tilt: Float(seconds) * 0.005), faces: 0, signals: read)
        }
        let contract = [
            page("page 1", at: 0, "Rental contract between the landlord and the tenant, section one: term begins 4821"),
            page("page 2", at: 8, "Section two: rent and deposit are due monthly on the first working day 1290"),
            page("page 3", at: 16, "Section three: termination requires written notice three months ahead, signed by both parties 7734"),
            page("page 3 again", at: 30, "Section three: termination requires written notice three months ahead, signed by both parties 7734 ok"),
        ]
        #expect(Grouper.textOverlap(contract[2].signals!.words!, contract[3].signals!.words!) > 0.8)
        let groups = Grouper.cluster(contract, mode: .aggressive, copies: [.init("page 1", "page 2")])
        #expect(groups.map(\.ids) == [["page 3", "page 3 again"]])
        #expect(groups.first?.kind == .document)
    }

    @Test func samePeopleGetMoreRoom() {
        let a = Grouper.Item(asset: asset("a", at: 0), print: featurePrint(0), faces: 2)
        let b = Grouper.Item(asset: asset("b", at: 30), print: featurePrint(0, tilt: 0.38), faces: 2)  // ≈ 0.38 > strict 0.35
        #expect(Grouper.cluster([a, b], mode: .strict).count == 1)
        let c = Grouper.Item(asset: asset("c", at: 30), print: featurePrint(0, tilt: 0.38), faces: 1)
        #expect(Grouper.cluster([a, c], mode: .strict).isEmpty)
    }

    @Test func peopleGroupByWhoIsInThem() {
        // One spot, a second apart, as at a party: who is in the shot decides, not the place.
        let (anna, ben) = (featurePrint(4), featurePrint(6))
        let shots = [
            Grouper.Item(asset: asset("anna", at: 0), print: featurePrint(0), faces: 1, people: [anna]),
            Grouper.Item(asset: asset("ben", at: 1), print: featurePrint(0, tilt: 0.05), faces: 1, people: [ben]),
            Grouper.Item(asset: asset("both", at: 2), print: featurePrint(0, tilt: 0.1), faces: 2, people: [ben, anna]),
            Grouper.Item(asset: asset("anna again", at: 3), print: featurePrint(0, tilt: 0.05), faces: 1, people: [featurePrint(4, tilt: 0.3)]),
            Grouper.Item(asset: asset("both again", at: 4), print: featurePrint(0), faces: 2, people: [anna, featurePrint(6, tilt: 0.2)]),
            Grouper.Item(asset: asset("nobody", at: 5), print: featurePrint(0), faces: 0),
        ]
        let groups = Set(Grouper.cluster(shots, mode: .aggressive).map { Set($0.ids) })
        #expect(groups == [["anna", "anna again"], ["both", "both again"]])
    }
}
