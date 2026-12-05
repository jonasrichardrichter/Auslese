//
//  LogFileTests.swift
//  AusleseTests
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import Testing

@testable import Auslese

struct LogFileTests {
    @Test func rotatesIntoOnePreviousFileAndExportsBothInOrder() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = LogFile(directory: directory, maxBytes: 200)

        for index in 0..<12 { file.write("INFO", "test", "line \(index)") }

        let lines = file.contents().split(separator: "\n")
        #expect(FileManager.default.fileExists(atPath: file.previous.path))
        #expect(lines.last?.hasSuffix("[INFO] test: line 11") == true)
        #expect(lines.count < 12)  // the oldest rotation was dropped
        let numbers = lines.compactMap { Int($0.split(separator: " ").last ?? "") }
        #expect(numbers == numbers.sorted())
    }
}
