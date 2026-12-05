//
//  LogExporter.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

/// The log files as one text file, read only when the user actually saves.
struct LogExport: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { _ in Data(LogFile.shared.contents().utf8) }
    }
}

extension View {
    /// A save panel for the log files, for attaching to bug reports.
    func logExporter(isPresented: Binding<Bool>) -> some View {
        fileExporter(
            isPresented: isPresented, item: LogExport(), contentTypes: [.plainText],
            defaultFilename: "Auslese Log \(Date.now.formatted(.iso8601.year().month().day())).txt"
        ) { result in
            switch result {
            case .success: Log.app.info("Logs exported")
            case .failure(let error): Log.app.error("Exporting logs failed: \(error)")
            }
        }
    }
}
