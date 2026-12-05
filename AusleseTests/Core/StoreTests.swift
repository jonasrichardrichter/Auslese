//
//  StoreTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import Testing

@testable import Auslese

struct StoreTests {
    @Test func roundTripsAnalysesDecisionsAndPreferences() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try Store(directory: directory)
        let analysis = PhotoAnalysis(featurePrint: featurePrint(2), signals: signals(faceSharpness: 3, eyes: 0.2, faces: 1))
        await store.save(analysis, id: "x", version: 42)
        await store.setDecisions(["x": Decision(keep: false, committed: false), "y": Decision(keep: true, committed: true)])
        await store.setDecisions(["y": nil])
        var preferences = Preferences()
        preferences.groupingBias = 0.03
        await store.save(preferences)

        let reopened = try Store(directory: directory)
        let cached = await reopened.analyses()["x"]
        #expect(cached?.version == 42)
        #expect(cached?.analysis.featurePrint == featurePrint(2))
        #expect(cached?.analysis.signals.eyesOpen == 0.2)
        #expect(await reopened.decisions() == ["x": Decision(keep: false, committed: false)])
        #expect(await reopened.preferences() == preferences)
    }

    @Test func savingAgainReplacesAndPruningRemovesOnlyTheGivenPhotos() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try Store(directory: directory)
        let analysis = PhotoAnalysis(featurePrint: featurePrint(1), signals: signals())
        await store.save(analysis, id: "a", version: 1)
        await store.save(analysis, id: "a", version: 2)  // edited photo
        await store.save(analysis, id: "b", version: 1)
        await store.save(analysis, id: "c", version: 1)
        #expect(await store.analyses()["a"]?.version == 2)
        #expect(await Set(store.analyzedIDs()) == ["a", "b", "c"])

        #expect(await store.removeAnalyses(["b", "gone"]) == 1)
        #expect(await Set(store.analyses().keys) == ["a", "c"])
    }
}
