//
//  Store.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import SQLite3

/// Local persistence: the analysis cache and review decisions in SQLite, preferences as JSON.
/// Nothing here is ever uploaded.
actor Store {
    struct Failure: Error, CustomStringConvertible { let description: String }
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private let db: OpaquePointer
    private let preferencesURL: URL

    init(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var handle: OpaquePointer?
        guard sqlite3_open(directory.appending(path: "Library.sqlite").path, &handle) == SQLITE_OK, let handle else {
            throw Failure(description: "Couldn't open the Auslese database.")
        }
        db = handle
        preferencesURL = directory.appending(path: "Preferences.json")
        try Self.exec(db, "PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;")
        if Self.userVersion(db) != Analyzer.version {
            try Self.exec(db, "DROP TABLE IF EXISTS analysis; PRAGMA user_version = \(Analyzer.version);")
        }
        try Self.exec(
            db,
            """
            CREATE TABLE IF NOT EXISTS analysis(id TEXT PRIMARY KEY, version REAL NOT NULL, print BLOB NOT NULL, signals BLOB NOT NULL);
            CREATE TABLE IF NOT EXISTS decision(id TEXT PRIMARY KEY, keep INTEGER NOT NULL, committed INTEGER NOT NULL, at REAL NOT NULL);
            """)
    }

    static var defaultDirectory: URL { .applicationSupportDirectory.appending(path: "Auslese") }

    // MARK: Analysis cache

    func analyses() -> [String: (version: Double, analysis: PhotoAnalysis)] {
        var result: [String: (Double, PhotoAnalysis)] = [:]
        let decoder = JSONDecoder()
        query("SELECT id, version, print, signals FROM analysis") { row in
            guard let id = sqlite3_column_text(row, 0).map({ String(cString: $0) }),
                let printBytes = sqlite3_column_blob(row, 2),
                let signalBytes = sqlite3_column_blob(row, 3),
                let signals = try? decoder.decode(QualitySignals.self, from: Data(bytes: signalBytes, count: Int(sqlite3_column_bytes(row, 3))))
            else { return }
            let count = Int(sqlite3_column_bytes(row, 2)) / MemoryLayout<Float>.size
            let print = Array(UnsafeBufferPointer(start: printBytes.assumingMemoryBound(to: Float.self), count: count))
            result[id] = (sqlite3_column_double(row, 1), PhotoAnalysis(featurePrint: print, signals: signals))
        }
        return result
    }

    func save(_ analysis: PhotoAnalysis, id: String, version: Double) {
        guard let signals = try? JSONEncoder().encode(analysis.signals) else { return }
        run("INSERT OR REPLACE INTO analysis(id, version, print, signals) VALUES (?, ?, ?, ?)") { statement in
            sqlite3_bind_text(statement, 1, id, -1, Self.transient)
            sqlite3_bind_double(statement, 2, version)
            analysis.featurePrint.withUnsafeBytes { _ = sqlite3_bind_blob(statement, 3, $0.baseAddress, Int32($0.count), Self.transient) }
            signals.withUnsafeBytes { _ = sqlite3_bind_blob(statement, 4, $0.baseAddress, Int32($0.count), Self.transient) }
        }
    }

    // MARK: Decisions

    func decisions() -> [String: Decision] {
        var result: [String: Decision] = [:]
        query("SELECT id, keep, committed FROM decision") { row in
            guard let id = sqlite3_column_text(row, 0).map({ String(cString: $0) }) else { return }
            result[id] = Decision(keep: sqlite3_column_int(row, 1) != 0, committed: sqlite3_column_int(row, 2) != 0)
        }
        return result
    }

    /// Writes the given decisions; `nil` forgets a photo's decision.
    func setDecisions(_ changes: [String: Decision?]) {
        transaction {
            for (id, decision) in changes {
                if let decision {
                    run("INSERT OR REPLACE INTO decision(id, keep, committed, at) VALUES (?, ?, ?, ?)") { statement in
                        sqlite3_bind_text(statement, 1, id, -1, Self.transient)
                        sqlite3_bind_int(statement, 2, decision.keep ? 1 : 0)
                        sqlite3_bind_int(statement, 3, decision.committed ? 1 : 0)
                        sqlite3_bind_double(statement, 4, Date.now.timeIntervalSinceReferenceDate)
                    }
                } else {
                    run("DELETE FROM decision WHERE id = ?") { sqlite3_bind_text($0, 1, id, -1, Self.transient) }
                }
            }
        }
    }

    func forgetDecisions() { try? Self.exec(db, "DELETE FROM decision") }

    // MARK: Preferences

    func preferences() -> Preferences {
        guard let data = try? Data(contentsOf: preferencesURL),
            let stored = try? JSONDecoder().decode(Preferences.self, from: data),
            stored.weights.count == Signal.allCases.count
        else { return Preferences() }
        return stored
    }

    func save(_ preferences: Preferences) {
        try? JSONEncoder().encode(preferences).write(to: preferencesURL, options: .atomic)
    }

    // MARK: SQLite helpers

    private func transaction(_ body: () -> Void) {
        try? Self.exec(db, "BEGIN")
        body()
        try? Self.exec(db, "COMMIT")
    }

    private func run(_ sql: String, bind: (OpaquePointer) -> Void) {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return }
        defer { sqlite3_finalize(statement) }
        bind(statement)
        sqlite3_step(statement)
    }

    private func query(_ sql: String, row: (OpaquePointer) -> Void) {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return }
        defer { sqlite3_finalize(statement) }
        while sqlite3_step(statement) == SQLITE_ROW { row(statement) }
    }

    private static func exec(_ db: OpaquePointer, _ sql: String) throws {
        var message: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(db, sql, nil, nil, &message) == SQLITE_OK else {
            defer { sqlite3_free(message) }
            throw Failure(description: message.map { String(cString: $0) } ?? "SQLite error")
        }
    }

    private static func userVersion(_ db: OpaquePointer) -> Int32 {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA user_version", -1, &statement, nil) == SQLITE_OK else { return 0 }
        defer { sqlite3_finalize(statement) }
        return sqlite3_step(statement) == SQLITE_ROW ? sqlite3_column_int(statement, 0) : 0
    }
}
