//
//  GroupDetail.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

struct GroupDetail: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var model = model
        ZStack {
            Group {
                switch model.layout {
                case .grid: GroupGrid(group: group)
                case .compare: CompareView(group: group)
                }
            }
            .id(group.id)
            .transition(.opacity)
        }
        // A quick crossfade between groups; short, because it happens on every arrow key.
        .animation(.easeOut(duration: 0.15), value: group.id)
        .safeAreaBar(edge: .bottom) { DecisionBar(group: group) }
        .navigationTitle(group.date?.formatted(date: .long, time: .shortened) ?? String(localized: .groupUndated))
        .navigationSubtitle(group.summary)
        .toolbar {
            ToolbarItem {
                Picker(.reviewToolbarLayout, selection: $model.layout) {
                    Label(.menuGrid, systemImage: "square.grid.2x2").tag(AppModel.Layout.grid)
                    Label(.menuCompare, systemImage: "rectangle.split.2x1").tag(AppModel.Layout.compare)
                }
                .pickerStyle(.segmented)
                .help(.reviewToolbarLayoutHelp)
            }
            if model.layout == .compare {
                ToolbarItem {
                    ControlGroup {
                        Button(.menuZoomOut, systemImage: "minus.magnifyingglass") { model.zoom.zoom(to: model.zoom.scale / 2) }
                            .disabled(!model.zoom.isZoomed)
                        Button(.menuZoomIn, systemImage: "plus.magnifyingglass") { model.zoom.zoom(to: model.zoom.scale * 2) }
                            .disabled(model.zoom.scale >= Zoom.range.upperBound)
                    } label: {
                        Label(.compareZoom, systemImage: "plus.magnifyingglass")
                    }
                    .help(.compareZoomHelp)
                }
            }
            ToolbarSpacer(.fixed)
            ToolbarItem {
                let count = model.pendingRemoval.count
                Button {
                    model.confirming = true
                } label: {
                    // Where staged photos go: the count rolls and the trash bounces, so a decision visibly lands here.
                    Label {
                        Text(count > 0 ? .reviewToolbarReviewDeletionsCount(count: count) : .reviewToolbarReviewDeletions)
                            .contentTransition(.numericText(value: Double(count)))
                    } icon: {
                        Image(systemName: "trash").symbolEffect(.bounce, value: reduceMotion ? 0 : count)
                    }
                }
                .animation(reduceMotion ? nil : .snappy, value: count)
                .labelStyle(.titleAndIcon)
                .buttonStyle(.glassProminent)
                .tint(Color.brand)
                .disabled(!model.hasStagedDecisions)
                .help(.reviewToolbarReviewDeletionsHelp)
            }
            .visibilityPriority(.high)  // the way out of the review never hides in the overflow menu
        }
    }
}

/// Every photo of the group at its own aspect ratio, as large as the window allows.
/// Very large groups keep a readable size and scroll.
struct GroupGrid: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        MosaicView(photos: group.photos, group: group, minRowHeight: 120)
    }
}

/// Positions photo cards using `Mosaic`; scrolls only when the photos can't fit.
struct MosaicView: View {
    let photos: [RankedPhoto]
    let group: PhotoGroup
    var minRowHeight: CGFloat = 0
    var rowCounts: ClosedRange<Int>?
    var dims = true
    var zoom: Binding<Zoom>?
    private let padding: CGFloat = 24
    private let spacing: CGFloat = 20

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let area = CGSize(width: max(0, geometry.size.width - padding * 2), height: max(0, geometry.size.height - padding * 2))
            let frames = Mosaic.frames(
                aspects: photos.map { model.aspectRatio(of: $0.id) }, in: area, spacing: spacing,
                minRowHeight: minRowHeight, rowCounts: rowCounts)
            let height = max(area.height, frames.map(\.maxY).max() ?? 0)
            ScrollViewReader { proxy in
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(zip(photos, frames)), id: \.0.id) { photo, frame in
                            PhotoCard(
                                photo: photo, rank: (group.photos.firstIndex { $0.id == photo.id } ?? 0) + 1, group: group,
                                maxPixel: max(frame.width, frame.height) > 600 ? AppModel.fullPixel : 1024, dims: dims, zoom: zoom
                            )
                            .frame(width: frame.width, height: frame.height)
                            .id(photo.id)
                            .position(x: frame.midX, y: frame.midY)
                        }
                    }
                    .frame(width: area.width, height: height, alignment: .topLeading)
                    .padding(padding)
                }
                .scrollDisabled(height <= area.height + 1)
                .onChange(of: model.focusedPhoto) { _, id in
                    if let id { withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(id) } }
                }
            }
        }
    }
}

#Preview("Group detail", traits: .fixedLayout(width: 960, height: 700)) {
    NavigationStack { GroupDetail(group: PreviewSource.groups[0]) }
        .environment(AppModel.preview())
}
