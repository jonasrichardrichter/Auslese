//
//  AppSettingsTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 06.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import Testing

@testable import Auslese

@MainActor
struct AppSettingsTests {
    @Test func savesAndLoadsEveryChoice() throws {
        let suite = "AppSettingsTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(AppSettings(defaults: defaults).grouping == .balanced && !AppSettings(defaults: defaults).hasCompletedOnboarding)

        var settings = AppSettings()
        (settings.grouping, settings.keepSuggestion, settings.protectFavorites) = (.strict, .allGood, false)
        (settings.removalTarget, settings.downloadForAnalysis, settings.collectionID) = (.album, false, "album")
        (settings.dateRange, settings.groupFilter, settings.hasCompletedOnboarding, settings.keepFun) = (.custom, .closeCalls, true, false)
        (settings.groupKind, settings.onlyFun, settings.groupSort) = (.burst, true, .mostSpace)
        settings.save(to: defaults)
        #expect(AppSettings(defaults: defaults) == settings)
    }

    @Test func customRangeWorksEitherWayRound() throws {
        var settings = AppSettings()
        settings.dateRange = .custom
        (settings.customStart, settings.customEnd) = (.now, .now - 10 * 86_400)  // "From" after "To"
        let scope = settings.scope
        let (start, end) = (try #require(scope.start), try #require(scope.end))
        #expect(start < end && end.timeIntervalSince(start) > 10 * 86_400)
    }
}
