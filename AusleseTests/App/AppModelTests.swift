//
//  AppModelTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import Testing

@testable import Auslese

@MainActor
struct AppModelTests {
    @Test func filterHidesReviewedGroupsAndShowsCloseCalls() {
        let model = AppModel.preview()
        let saved = model.groupFilter
        defer { model.groupFilter = saved }  // the filter is a setting; leave the user's choice alone

        model.groupFilter = .closeCalls
        #expect(model.visibleGroups.map(\.id) == ["preview-0", "preview-2"])
        model.select("preview-0")
        model.accept()  // done, so hidden: on to the next close call
        #expect(model.selection == "preview-2")

        model.groupFilter = .unreviewed
        #expect(model.visibleGroups.map(\.id) == ["preview-1", "preview-2"])
        model.select("preview-0")
        model.moveGroup(1)  // from a hidden group to its next visible neighbor
        #expect(model.selection == "preview-1")
    }

    @Test func reviewAlbumCommitsWithoutFreeingSpace() async {
        let model = AppModel.preview(staged: true)
        let saved = model.removalTarget
        defer { model.removalTarget = saved }

        model.removalTarget = .album
        let removal = model.pendingRemoval
        await model.commit()
        #expect(!removal.isEmpty && model.pendingRemoval.isEmpty)
        #expect(removal.allSatisfy { model.decisions[$0] == Decision(keep: false, committed: true) })
        #expect(model.celebration == AppModel.CleanupSummary(deleted: removal.count, bytes: 0, groups: 1, kept: 1, toAlbum: true))
    }
}
