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
            GroupPhotos(group: group)
                .id(group.id)
                .transition(.opacity)
        }
        // A quick crossfade between groups; short, because it happens on every arrow key.
        .animation(.easeOut(duration: 0.15), value: group.id)
        // Grid ⇄ Compare: the photos glide to their new places, the rest fade.
        .animation(reduceMotion ? nil : .snappy(duration: 0.35), value: model.layout)
        .safeAreaBar(edge: .bottom) { DecisionBar(group: group) }
        .navigationTitle(group.date?.formatted(date: .long, time: .shortened) ?? String(localized: .groupUndated))
        .navigationSubtitle(group.summary)
        .toolbar {
            // Left of the layout switch, so the switch stays put when they appear.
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
            .hidden(model.layout != .compare)
            ToolbarItem {
                Picker(.reviewToolbarLayout, selection: $model.layout) {
                    Label(.menuGrid, systemImage: "square.grid.2x2").tag(AppModel.Layout.grid)
                    Label(.menuCompare, systemImage: "rectangle.split.2x1").tag(AppModel.Layout.compare)
                }
                .pickerStyle(.segmented)
                .help(.reviewToolbarLayoutHelp)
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

/// Grid: every photo of the group at its own aspect ratio, as large as the window allows; very large groups
/// keep a readable size and scroll. Compare: the current pick next to the focused photo, both undimmed, as large
/// as possible and zooming together, with a filmstrip for the rest. One view for both, so a switch moves the
/// photos instead of replacing them.
struct GroupPhotos: View {
    let group: PhotoGroup
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let compare = model.layout == .compare
        VStack(spacing: 0) {
            MosaicView(
                photos: compare ? pair : group.photos, group: group, minRowHeight: compare ? 0 : 120,
                rowCounts: compare ? 1...1 : nil, dims: !compare, zoom: compare ? $model.zoom : nil)
            if compare, group.photos.count > 2 {
                Filmstrip(group: group).transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    /// The current pick and the focused photo, or the next one when the pick is focused.
    private var pair: [RankedPhoto] {
        let pick = group.photos.first { model.keeps($0.id, in: group) } ?? group.photos[0]
        let other = group.photos.first { $0.id == model.focusedPhoto && $0.id != pick.id } ?? group.photos.first { $0.id != pick.id }
        return [pick] + [other].compactMap { $0 }
    }
}

/// Positions photo cards using `Mosaic`; scrolls only when the photos can't fit.
///
/// Scrolling costs every built card's glass some work on each frame, and building a card mid-scroll costs a frame
/// of its own. So a mosaic builds all its cards unless it is far taller than the window; then only the cards near
/// the view are built and the rest wait as empty frames, so a large group costs what fits on screen.
struct MosaicView: View {
    let photos: [RankedPhoto]
    let group: PhotoGroup
    var minRowHeight: CGFloat = 0
    var rowCounts: ClosedRange<Int>?
    var dims = true
    var zoom: Binding<Zoom>?
    private let padding: CGFloat = 24
    private let spacing: CGFloat = 20
    /// The scroll offset is followed in steps this tall, so scrolling updates the mosaic now and then, not every frame;
    /// small steps build few cards at a time.
    private static let step: CGFloat = 100
    /// Cards this far outside the view are built already, so they are ready before they scroll in.
    private static let margin: CGFloat = 150

    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale
    @State private var scrollStep = 0

    var body: some View {
        GeometryReader { geometry in
            let area = CGSize(width: max(0, geometry.size.width - padding * 2), height: max(0, geometry.size.height - padding * 2))
            let frames = Mosaic.frames(
                aspects: photos.map { model.aspectRatio(of: $0.id) }, in: area, spacing: spacing,
                minRowHeight: minRowHeight, rowCounts: rowCounts)
            let height = max(area.height, frames.map(\.maxY).max() ?? 0)
            let scrolls = height > area.height + 1
            let top = CGFloat(scrollStep) * Self.step - padding  // in the cards' coordinates
            let near = (top - Self.margin)...(top + Self.step + geometry.size.height + Self.margin)
            let buildsAll = height <= 2 * (near.upperBound - near.lowerBound)
            ScrollViewReader { proxy in
                ScrollView {
                    // One container for all the cards' glass: cheaper to scroll than a container per glass shape.
                    GlassEffectContainer(spacing: 6) {
                        ZStack(alignment: .topLeading) {
                            ForEach(Array(zip(photos, frames)), id: \.0.id) { photo, frame in
                                Group {
                                    if buildsAll || near.overlaps(frame.minY...frame.maxY) {
                                        PhotoCard(
                                            photo: photo, rank: (group.photos.firstIndex { $0.id == photo.id } ?? 0) + 1, group: group,
                                            maxPixel: Self.pixels(for: frame.size, scale: displayScale), dims: dims, zoom: zoom,
                                            size: frame.size)
                                    } else {
                                        Color.clear
                                    }
                                }
                                .frame(width: frame.width, height: frame.height)
                                .id(photo.id)  // empty frames too, so the focus can scroll to any photo
                                .position(x: frame.midX, y: frame.midY)
                            }
                        }
                        .frame(width: area.width, height: height, alignment: .topLeading)
                        .padding(padding)
                    }
                }
                .scrollDisabled(!scrolls)
                .onScrollGeometryChange(for: Int.self) {
                    Int($0.visibleRect.minY / Self.step)
                } action: {
                    scrollStep = $1
                }
                .modifier(ScrollToFocus(proxy: proxy, scrolls: scrolls))
            }
        }
    }

    /// The smallest usual image size that is sharp at `size` on this display: a small card needn't decode a large copy.
    static func pixels(for size: CGSize, scale: CGFloat) -> Int {
        let needed = Int(max(size.width, size.height) * scale)
        return [512, 1024].first { needed <= $0 } ?? AppModel.fullPixel
    }
}

/// Keeps the focused photo in view. Its own modifier, so a focus change doesn't lay out the mosaic again;
/// and only when the photos scroll at all, as a scroll request costs a pass even when nothing moves.
private struct ScrollToFocus: ViewModifier {
    let proxy: ScrollViewProxy
    let scrolls: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.onChange(of: model.focusedPhoto) { _, id in
            if scrolls, let id { withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(id) } }
        }
    }
}

#Preview("Group detail", traits: .fixedLayout(width: 960, height: 700)) {
    NavigationStack { GroupDetail(group: PreviewSource.groups[0]) }
        .environment(AppModel.preview())
}

#Preview("Compare", traits: .fixedLayout(width: 960, height: 700)) {
    let model = AppModel.preview()
    model.layout = .compare
    return NavigationStack { GroupDetail(group: PreviewSource.groups[0]) }.environment(model)
}

#Preview("Compare, two photos", traits: .fixedLayout(width: 960, height: 640)) {
    let model = AppModel.preview()
    model.layout = .compare
    return GroupPhotos(group: PreviewSource.groups[2]).environment(model)
}
