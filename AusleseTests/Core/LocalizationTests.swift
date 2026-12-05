//
//  LocalizationTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import Testing

@testable import Auslese

/// Every language resolves the general keys, with working plurals and reordered arguments.
struct LocalizationTests {
    @Test(arguments: ["en", "de", "fr", "es"])
    func resolvesKeysPluralsAndArguments(_ language: String) {
        func text(_ resource: LocalizedStringResource) -> String {
            var resource = resource
            resource.locale = Locale(identifier: language)
            return String(localized: resource)
        }

        #expect(text(.actionKeep) != "action.keep")
        #expect(text(.confirmTitleDelete(count: 1)) != text(.confirmTitleDelete(count: 3)))
        #expect(text(.groupSummary(kind: "X", photos: 1)).hasPrefix("X · 1 "))

        let spoken = text(.accessibilityPhotoKeeping(rank: 2, count: 5, standing: "S", reasons: "R"))
        #expect(spoken.contains("2") && spoken.contains("5") && spoken.contains("S") && spoken.hasSuffix("R"))
    }

    @Test func englishIsInTheCatalog() {
        var resource = LocalizedStringResource.confirmTitleDelete(count: 1)
        resource.locale = Locale(identifier: "en")
        #expect(String(localized: resource) == "Delete 1 Photo?")
    }
}
