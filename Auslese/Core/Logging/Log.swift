//
//  Log.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import OSLog
import Synchronization

/// Logs to the unified log (Console.app) and, from `info` up, to a small rolling file that
/// Help → Export Logs… saves for bug reports.
///
/// Messages are public in both places: log counts, timings, settings and errors, never photo
/// content, names, places or identifiers.
nonisolated struct Log: Sendable {
    static let subsystem = "eu.jonasrichter.auslese"

    static let app = Log("app")
    static let scan = Log("scan")
    static let photos = Log("photos")
    static let store = Log("store")
    static let review = Log("review")

    /// Intervals for Instruments (Points of Interest): update, image, analyze, copies, group, style, rank.
    /// `scripts/profile.sh` records and summarizes them.
    static let signposter = OSSignposter(subsystem: subsystem, category: .pointsOfInterest)

    let category: String
    private let logger: Logger

    init(_ category: String) {
        self.category = category
        logger = Logger(subsystem: Self.subsystem, category: category)
    }

    /// Console only; never written to the file.
    func debug(_ message: String) { logger.debug("\(message, privacy: .public)") }

    func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
        LogFile.shared.write("INFO", category, message)
    }

    func notice(_ message: String) {
        logger.notice("\(message, privacy: .public)")
        LogFile.shared.write("NOTICE", category, message)
    }

    func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
        LogFile.shared.write("ERROR", category, message)
    }
}

/// Appends log lines to `~/Library/Logs/Auslese/Auslese.log` (inside the app's container); past `maxBytes` it becomes `Auslese.1.log` and a new file starts,
/// so at most two files exist.
nonisolated final class LogFile: Sendable {
    static let shared = LogFile(directory: .libraryDirectory.appending(path: "Logs/Auslese"))

    let current: URL
    let previous: URL
    private let maxBytes: UInt64
    private let handle = Mutex<FileHandle?>(nil)

    init(directory: URL, maxBytes: UInt64 = 1_000_000) {
        current = directory.appending(path: "Auslese.log")
        previous = directory.appending(path: "Auslese.1.log")
        self.maxBytes = maxBytes
    }

    func write(_ level: String, _ category: String, _ message: String) {
        let line = Data("\(Date.now.formatted(.iso8601)) [\(level)] \(category): \(message)\n".utf8)
        handle.withLock { handle in
            if handle == nil { handle = open() }
            guard let file = handle else { return }
            try? file.write(contentsOf: line)
            if let size = try? file.offset(), size > maxBytes {
                try? file.close()
                try? FileManager.default.removeItem(at: previous)
                try? FileManager.default.moveItem(at: current, to: previous)
                handle = open()
            }
        }
    }

    /// Both files, oldest line first.
    func contents() -> String {
        handle.withLock { _ in
            [previous, current].compactMap { try? String(contentsOf: $0, encoding: .utf8) }.joined()
        }
    }

    private func open() -> FileHandle? {
        let manager = FileManager.default
        try? manager.createDirectory(at: current.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !manager.fileExists(atPath: current.path) { manager.createFile(atPath: current.path, contents: nil) }
        let file = try? FileHandle(forWritingTo: current)
        _ = try? file?.seekToEnd()
        return file
    }
}

nonisolated extension ContinuousClock.Instant {
    /// Time since this instant, for logs ("1.24 sec").
    var elapsed: String {
        (.now - self).formatted(.units(allowed: [.seconds, .milliseconds], width: .abbreviated, fractionalPart: .show(length: 0)))
    }
}
