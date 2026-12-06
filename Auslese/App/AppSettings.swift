//
//  AppSettings.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 06.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation

/// What the user chose in onboarding and Settings, each value under its own `UserDefaults` key.
/// `AppModel` saves it on every change and reacts to what changed.
struct AppSettings: Equatable {
    /// Which photos start out as "keep" before the user decides.
    enum KeepSuggestion: String, CaseIterable, Identifiable {
        case best, allGood
        var id: Self { self }
    }

    enum DateRange: String, CaseIterable, Identifiable {
        case any, month, year, custom
        var id: Self { self }
    }

    /// Which groups the sidebar lists: all, the ones not reviewed yet, the close calls among those, or the reviewed ones.
    enum GroupFilter: String, CaseIterable, Identifiable {
        case all, unreviewed, closeCalls, reviewed
        var id: Self { self }
    }

    /// The sidebar's order.
    enum GroupSort: String, CaseIterable, Identifiable {
        case newest, oldest, mostSpace, mostPhotos
        var id: Self { self }
    }

    /// Where photos marked for deletion go when the user confirms.
    enum RemovalTarget: String, CaseIterable, Identifiable {
        case recentlyDeleted, album
        var id: Self { self }
    }

    var grouping = GroupingMode.balanced
    var keepSuggestion = KeepSuggestion.best
    var protectFavorites = true
    var keepFun = true
    /// Every shot of an exposure bracket stays, for merging later; off, only the best-exposed one.
    var keepBrackets = true
    var removalTarget = RemovalTarget.recentlyDeleted
    var downloadForAnalysis = true
    /// Single photos that failed outright come in groups per day (`Misfire`).
    var findMisfires = true
    /// The last scan selection is remembered, so later launches go straight to review.
    var collectionID: String?
    var dateRange = DateRange.any
    var customStart = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    var customEnd = Date.now
    var groupFilter = GroupFilter.all
    /// Only groups of this kind; nil for every kind.
    var groupKind: GroupKind?
    /// Only groups with a fun shot; applies while fun shots are kept (`keepFun`).
    var onlyFun = false
    var groupSort = GroupSort.newest
    var hasCompletedOnboarding = false

    /// A first launch: nothing chosen yet.
    init() {}

    init(defaults: UserDefaults) {
        grouping = defaults.string(forKey: "grouping").flatMap(GroupingMode.init) ?? grouping
        keepSuggestion = defaults.string(forKey: "keepSuggestion").flatMap(KeepSuggestion.init) ?? keepSuggestion
        protectFavorites = defaults.object(forKey: "protectFavorites") as? Bool ?? protectFavorites
        keepFun = defaults.object(forKey: "keepFun") as? Bool ?? keepFun
        keepBrackets = defaults.object(forKey: "keepBrackets") as? Bool ?? keepBrackets
        removalTarget = defaults.string(forKey: "removalTarget").flatMap(RemovalTarget.init) ?? removalTarget
        downloadForAnalysis = defaults.object(forKey: "downloadForAnalysis") as? Bool ?? downloadForAnalysis
        findMisfires = defaults.object(forKey: "findMisfires") as? Bool ?? findMisfires
        collectionID = defaults.string(forKey: "collectionID")
        dateRange = defaults.string(forKey: "dateRange").flatMap(DateRange.init) ?? dateRange
        customStart = defaults.object(forKey: "customStart") as? Date ?? customStart
        customEnd = defaults.object(forKey: "customEnd") as? Date ?? customEnd
        groupFilter = defaults.string(forKey: "groupFilter").flatMap(GroupFilter.init) ?? groupFilter
        groupKind = defaults.string(forKey: "groupKind").flatMap(GroupKind.init)
        onlyFun = defaults.bool(forKey: "onlyFun")
        groupSort = defaults.string(forKey: "groupSort").flatMap(GroupSort.init) ?? groupSort
        hasCompletedOnboarding = defaults.bool(forKey: "hasCompletedOnboarding")
    }

    func save(to defaults: UserDefaults) {
        defaults.set(grouping.rawValue, forKey: "grouping")
        defaults.set(keepSuggestion.rawValue, forKey: "keepSuggestion")
        defaults.set(protectFavorites, forKey: "protectFavorites")
        defaults.set(keepFun, forKey: "keepFun")
        defaults.set(keepBrackets, forKey: "keepBrackets")
        defaults.set(removalTarget.rawValue, forKey: "removalTarget")
        defaults.set(downloadForAnalysis, forKey: "downloadForAnalysis")
        defaults.set(findMisfires, forKey: "findMisfires")
        defaults.set(collectionID, forKey: "collectionID")
        defaults.set(dateRange.rawValue, forKey: "dateRange")
        defaults.set(customStart, forKey: "customStart")
        defaults.set(customEnd, forKey: "customEnd")
        defaults.set(groupFilter.rawValue, forKey: "groupFilter")
        defaults.set(groupKind?.rawValue, forKey: "groupKind")
        defaults.set(onlyFun, forKey: "onlyFun")
        defaults.set(groupSort.rawValue, forKey: "groupSort")
        defaults.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding")
    }

    /// What a scan reads: the album and the time range.
    var scope: ScanScope {
        let calendar = Calendar.current
        var scope = ScanScope(collectionID: collectionID)
        switch dateRange {
        case .any:
            break
        case .month:
            scope.start = calendar.date(byAdding: .day, value: -30, to: .now)
        case .year:
            scope.start = calendar.date(byAdding: .year, value: -1, to: .now)
        case .custom:
            // "From" after "To" still means the days between them, not an empty range.
            let (from, to) = (min(customStart, customEnd), max(customStart, customEnd))
            scope.start = calendar.startOfDay(for: from)
            scope.end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: to))
        }
        return scope
    }
}
