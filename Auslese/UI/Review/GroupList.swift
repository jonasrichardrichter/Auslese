//
//  GroupList.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

struct GroupList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List(selection: Binding(get: { model.selection }, set: { model.select($0) })) {
            ForEach(model.groups) { GroupRow(group: $0) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { ScanStatus() }
    }
}

struct GroupRow: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            PhotoImage(id: group.photos[0].id, maxPixel: 120, cornerRadius: 4)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(group.date?.formatted(date: .abbreviated, time: .shortened) ?? "Undated")
                    .lineLimit(1)
                Label(group.summary, systemImage: group.kind.symbol)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if model.isDone(group) {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .green)
                    .help("Reviewed")
                    .accessibilityLabel("Reviewed")
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .animation(.spring(duration: 0.35, bounce: 0.5), value: model.isDone(group))
    }
}

struct ScanStatus: View {
    @Environment(AppModel.self) private var model

    /// An opaque card, so rows scrolling underneath never bleed through.
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let progress = model.progress {
                HStack(spacing: 8) {
                    Image(systemName: progress.downloading ? "icloud.and.arrow.down" : "sparkle.magnifyingglass")
                        .foregroundStyle(Color.brand)
                        .symbolEffect(.pulse)
                    Text(
                        progress.total == 0
                            ? "Reading library…"
                            : progress.downloading
                                ? "Downloading \(progress.remainingInCloud.formatted()) from iCloud…"
                                : "Analyzing \(progress.done.formatted()) of \(progress.total.formatted())"
                    )
                    .font(.callout.weight(.medium))
                    Spacer(minLength: 0)
                    Button("Stop", systemImage: "xmark", action: model.stopScan)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .controlSize(.small)
                        .help("Stop scanning")
                }
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                if !model.groups.isEmpty {
                    Text("\(model.groups.count.formatted()) groups found so far").font(.caption).foregroundStyle(.secondary)
                }
            } else if model.isUpdating {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Loading library…").font(.callout.weight(.medium))
                }
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("\(model.reviewedCount.formatted()) of \(model.groups.count.formatted()) reviewed")
                        .font(.callout.weight(.medium))
                        .contentTransition(.numericText())
                }
                ProgressView(value: Double(model.reviewedCount), total: Double(max(model.groups.count, 1)))
                    .tint(.green)
                if model.reclaimableBytes > 0 {
                    Label("About \(model.reclaimableBytes.fileSize) can be freed", systemImage: "internaldrive")
                        .contentTransition(.numericText())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if model.skippedInCloud > 0 {
                    Label("\(model.skippedInCloud.formatted()) iCloud-only photos not analyzed", systemImage: "icloud.slash")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .animation(.snappy(duration: 0.3), value: model.reviewedCount)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.separator, lineWidth: 0.5) }
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        .padding(10)
    }
}

#Preview("Group list", traits: .fixedLayout(width: 300, height: 600)) {
    GroupList().environment(AppModel.preview())
}
