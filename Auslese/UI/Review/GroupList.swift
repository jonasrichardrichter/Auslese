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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var model = model
        let groups = model.visibleGroups
        ScrollViewReader { proxy in
            List(selection: Binding(get: { model.selection }, set: { model.select($0) })) {
                ForEach(groups) { GroupRow(group: $0) }
            }
            .animation(reduceMotion ? nil : .snappy, value: groups.map(\.id))
            .overlay {
                if groups.isEmpty, !model.groups.isEmpty {
                    ContentUnavailableView(
                        model.groupFilter == .closeCalls ? .groupFilterNoCloseCalls : .groupFilterNothingLeft,
                        systemImage: model.groupFilter == .closeCalls ? "scale.3d" : "checkmark.circle")
                }
            }
            .safeAreaBar(edge: .top) {
                Picker(.groupFilterLabel, selection: $model.groupFilter) {
                    ForEach(AppModel.GroupFilter.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help(.groupFilterHelp)
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { ScanStatus() }
            // Keyboard moves the selection from the detail; scroll just enough to keep it in view.
            .onChange(of: model.selection) { _, id in
                guard let id else { return }
                withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo(id) }
            }
        }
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
                Text(group.date?.formatted(date: .abbreviated, time: .shortened) ?? String(localized: .groupUndated))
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
                    .help(.groupReviewed)
                    .accessibilityLabel(.groupReviewed)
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

    /// A glass card floating over the list, like the rest of the chrome.
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let progress = model.progress {
                HStack(spacing: 8) {
                    Image(systemName: progress.downloading ? "icloud.and.arrow.down" : "sparkle.magnifyingglass")
                        .foregroundStyle(Color.brand)
                        .symbolEffect(.pulse)
                    Text(
                        progress.total == 0
                            ? .scanStatusReading
                            : progress.downloading
                                ? .scanStatusDownloading(count: progress.remainingInCloud.formatted())
                                : .scanStatusAnalyzing(done: progress.done.formatted(), total: progress.total.formatted())
                    )
                    .font(.callout.weight(.medium))
                    Spacer(minLength: 0)
                    Button(.actionStop, systemImage: "xmark", action: model.stopScan)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .controlSize(.small)
                        .help(.scanStopHelp)
                }
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                if !model.groups.isEmpty {
                    Text(.scanStatusGroupsFound(count: model.groups.count)).font(.caption).foregroundStyle(.secondary)
                }
            } else if model.isUpdating {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(.scanStatusLoading).font(.callout.weight(.medium))
                }
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text(.scanStatusReviewed(reviewed: model.reviewedCount.formatted(), total: model.groups.count.formatted()))
                        .font(.callout.weight(.medium))
                        .contentTransition(.numericText())
                }
                ProgressView(value: Double(model.reviewedCount), total: Double(max(model.groups.count, 1)))
                    .tint(.green)
                if model.reclaimableBytes > 0 {
                    Label(.scanStatusReclaimable(size: model.reclaimableBytes.fileSize), systemImage: "internaldrive")
                        .contentTransition(.numericText())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if model.skippedInCloud > 0 {
                    Label(.scanStatusSkippedInCloud(count: model.skippedInCloud), systemImage: "icloud.slash")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .animation(.snappy(duration: 0.3), value: model.reviewedCount)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(in: .rect(cornerRadius: 14))
        .padding(10)
    }
}

#Preview("Group list", traits: .fixedLayout(width: 300, height: 600)) {
    GroupList().environment(AppModel.preview())
}

#Preview("Scan status", traits: .fixedLayout(width: 300, height: 160)) {
    ScanStatus()
        .padding(.vertical)
        .background(.linearGradient(colors: [.brand.opacity(0.4), .clear], startPoint: .top, endPoint: .bottom))
        .environment(AppModel.preview())
}
