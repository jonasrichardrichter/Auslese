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

    @Test func undoAndRedoADoneGroup() {
        let model = AppModel.preview()
        model.select("preview-0")
        #expect(model.undoTitle == nil && model.redoTitle == nil)

        model.accept()
        let staged = model.decisions
        #expect(staged.count == 3 && model.undoTitle?.contains(String(localized: .actionDone)) == true)
        #expect(model.selection != "preview-0")

        model.undo()
        #expect(model.decisions.isEmpty && model.selection == "preview-0")
        #expect(model.undoTitle == nil && model.redoTitle != nil)

        model.redo()
        #expect(model.decisions == staged && model.redoTitle == nil)
    }

    @Test func reviewAlbumCommitsWithoutFreeingSpace() async throws {
        let model = AppModel.preview(staged: true)
        let saved = (model.removalTarget, model.keepSuggestion)
        defer { (model.removalTarget, model.keepSuggestion) = saved }

        (model.removalTarget, model.keepSuggestion) = (.album, .best)
        let removal = model.pendingRemoval
        await model.commit()
        #expect(!removal.isEmpty && model.pendingRemoval.isEmpty)
        #expect(removal.allSatisfy { model.decisions[$0] == Decision(keep: false, committed: true) })
        let cleanup = try #require(model.celebration)
        #expect((cleanup.deleted, cleanup.bytes, cleanup.groups, cleanup.kept) == (removal.count, 0, 1, 1))
        #expect(cleanup.toAlbum && cleanup.agreed == 1)  // kept just the best, as suggested
    }
}
