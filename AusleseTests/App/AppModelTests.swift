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
}
