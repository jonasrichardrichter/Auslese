//
//  ExplanationTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 06.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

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
}
