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
                // Letters are review shortcuts (K, D, R), not a search: without an empty equivalent, type select
                // reads the text of every row before the key reaches the menu, over a second in a large library.
                // The HStack is for Xcode Previews: they swap in GroupRow's body, and a row that is only a swapped body
                // crashes the list.
                ForEach(groups) { group in
                    HStack { GroupRow(group: group) }.typeSelectEquivalent(Text(verbatim: ""))
                }
            }
            .animation(reduceMotion ? nil : .snappy, value: groups.map(\.id))
            .overlay {
                if groups.isEmpty, !model.groups.isEmpty {
                    switch model.settings.groupFilter {
                    case .closeCalls: ContentUnavailableView(.groupFilterNoCloseCalls, systemImage: "scale.3d")
                    case .unreviewed: ContentUnavailableView(.groupFilterNothingLeft, systemImage: "checkmark.circle")
                    case .reviewed: ContentUnavailableView(.groupFilterNoneReviewed, systemImage: "circle.dashed")
                    case .all: ContentUnavailableView(.groupFilterNoMatches, systemImage: "line.3.horizontal.decrease.circle")
                    }
                }
            }
            .toolbar {
                ToolbarItem {
                    Menu {
                        GroupFilterOptions(model: model)
                    } label: {
                        // Filled and tinted while it hides groups, so a shorter list never looks like missing groups.
                        Label(
                            .groupFilterButton,
                            systemImage: model.isFiltering ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                    }
                    .tint(model.isFiltering ? Color.brand : nil)
                    .help(.groupFilterHelp)
                }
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

/// Which groups the sidebar lists and in what order; in the sidebar's filter menu and the View menu.
struct GroupFilterOptions: View {
    @Bindable var model: AppModel

    var body: some View {
        Picker(.groupFilterLabel, selection: $model.settings.groupFilter) {
            ForEach(AppSettings.GroupFilter.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.inline)
        Picker(.groupFilterKind, selection: $model.settings.groupKind) {
            Text(.groupFilterAnyKind).tag(GroupKind?.none)
            ForEach(GroupKind.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol).tag(GroupKind?.some($0)) }
        }
        .pickerStyle(.inline)
        Toggle(isOn: $model.settings.onlyFun) {
            Label(.groupFilterOnlyFun, systemImage: "party.popper")
        }
        .disabled(!model.settings.keepFun)  // without kept fun shots there is nothing to filter by
        Divider()
        Picker(.groupSortLabel, selection: $model.settings.groupSort) {
            ForEach(AppSettings.GroupSort.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.inline)
    }
}

struct GroupRow: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.5), value: model.isDone(group))
    }
}

struct ScanStatus: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A glass card floating over the list, like the rest of the chrome.
    var body: some View {
        let phase = model.progress != nil ? 0 : model.isUpdating ? 1 : 2
        VStack(alignment: .leading, spacing: 8) {
            if let progress = model.progress {
                HStack(spacing: 8) {
                    Image(systemName: progress.downloading ? "icloud.and.arrow.down" : "sparkle.magnifyingglass")
                        .foregroundStyle(Color.brand)
                        .symbolEffect(.pulse)
                        .contentTransition(.symbolEffect(.replace))
                        .animation(.default, value: progress.downloading)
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
                    Text(.scanStatusGroupsFound(count: model.groups.count))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText(value: Double(model.groups.count)))
                }
            } else if model.isUpdating {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(.scanStatusLoading).font(.callout.weight(.medium))
                }
            } else {
                ReviewedSummary()
                if model.skippedInCloud > 0 {
                    Label(.scanStatusSkippedInCloud(count: model.skippedInCloud), systemImage: "icloud.slash")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(in: .rect(cornerRadius: 14))
        .padding(10)
        // The card reshapes between scanning, loading and the summary, and found groups count up, instead of jumping.
        .animation(reduceMotion ? nil : .snappy(duration: 0.35), value: phase)
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: model.groups.count)
    }
}

/// How far the review is. Its own view, so scan progress doesn't count reviewed groups on every photo,
/// and a decision counts them only once.
private struct ReviewedSummary: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let (reviewed, reclaimable) = (model.reviewedCount, model.reclaimableBytes)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text(.scanStatusReviewed(reviewed: reviewed.formatted(), total: model.groups.count.formatted()))
                    .font(.callout.weight(.medium))
                    .contentTransition(.numericText())
            }
            if reviewed > 0 {  // at 0 the bar is a lone dot; the line above already says 0
                ProgressView(value: Double(reviewed), total: Double(max(model.groups.count, 1)))
                    .tint(.green)
            }
            if reclaimable > 0 {
                Label(.scanStatusReclaimable(size: reclaimable.fileSize), systemImage: "internaldrive")
                    .contentTransition(.numericText())
                    .accessibilityLabel(.scanStatusReclaimableSpoken(size: reclaimable.fileSize))  // "about", not "tilde"
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .animation(.snappy(duration: 0.3), value: reviewed)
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
