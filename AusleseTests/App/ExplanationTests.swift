//
//  ExplanationTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 06.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import AppKit
import SwiftUI
import Testing

@testable import Auslese

@MainActor
struct ExplanationTests {
    @Test func showsMoreChipsTheMoreRoomItGets() {
        let photo = RankedPhoto(
            id: "a", score: 1, standing: .weaker,
            reasons: [
                .init(signal: .sharpness, kind: .weakness), .init(signal: .exposure, kind: .weakness), .init(signal: .horizon, kind: .weakness),
            ])
        let explanation = Explanation(photo: photo, fun: true)
        let fits = stride(from: 0, through: 1200, by: 5).map { explanation.fit(explanation.reasons, in: CGFloat($0)) }
        // How much each choice shows, in `ViewThatFits`'s order.
        let shown = fits.map { fit in
            switch fit {
            case .nothing: 0
            case .standingOnly: 1
            case .chips(let count, let compact): compact ? 2 : 3 + count
            }
        }
        #expect(fits.first == .nothing)
        #expect(fits.last == .chips(3, compact: false))
        #expect(shown == shown.sorted())
        #expect(Set(shown) == Set(0...6))  // every step is reached: none is skipped for lack of a width in between
    }

    /// A chip shows what a reason is about and which way it counts; what was learned from the user is tinted.
    @Test func reasonsShowTheirSignalAndWhatWasLearned() {
        let photo = RankedPhoto(
            id: "a", score: 1, standing: .weaker,
            reasons: [.init(signal: .eyesOpen, kind: .eyesClosed), .init(signal: .sharpness, kind: .weakness)])
        let chips = Explanation(photo: photo, learned: [.sharpness]).reasons
        #expect(chips.map(\.symbol) == ["eye.slash", Signal.sharpness.symbol])
        #expect(chips.allSatisfy { $0.color == Standing.weaker.color })
        #expect(chips[0].tint == nil && chips[0].help == nil)
        #expect(chips[1].tint == .brand && chips[1].help == photo.learnedExplanation(.sharpness))
        let best = RankedPhoto(id: "b", score: 2, standing: .best, reasons: [.init(signal: .style, kind: .strength)])
        #expect(Explanation(photo: best).reasons[0].color == Standing.good.color)
        #expect(best.learnedExplanation(.style) == String(localized: .reasonLearnedStyleFirst))
    }

    /// No symbol stands for two things: each signal has its own, apart from keep, delete, best, learning and screenshots.
    @Test func everySignalHasItsOwnSymbol() {
        let symbols = Signal.allCases.map(\.symbol) + ["eye.slash"]
        #expect(Set(symbols).count == symbols.count)
        #expect(Set(symbols).isDisjoint(with: ["checkmark", "xmark", "trash", "star.fill", "sparkles", "camera.viewfinder"]))
        #expect(symbols.allSatisfy { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil })
    }
}
