//
//  PhotoViews.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// Loads a photo through the model (local first, iCloud when needed).
/// `fill` is for frames that already have the photo's aspect ratio: no letterboxing, rounded cell.
struct PhotoImage: View {
    let id: String
    let maxPixel: Int
    var cornerRadius: CGFloat = 6
    var fill = false

    @Environment(AppModel.self) private var model
    @State private var image: CGImage?
    @State private var shown: String?
    @State private var failed = false

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: fill ? .fill : .fit)
                        .clipShape(.rect(cornerRadius: fill ? 0 : cornerRadius))
                } else if failed {
                    Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.tertiary).font(.title2)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .background(fill ? Color.secondary.opacity(0.08) : .clear)
            .clipShape(.rect(cornerRadius: fill ? cornerRadius : 0))
            .task(id: "\(id)@\(maxPixel)") {
                if shown != id { (image, failed) = (nil, false) }  // a sharper copy of the same photo replaces it without a flash
                let start = ContinuousClock.now
                if let loaded = await model.image(id, maxPixel: maxPixel) {
                    withAnimation(.photoArrival(since: start)) { (image, shown) = (loaded, id) }
                }
                failed = image == nil && !Task.isCancelled  // scrolled away: the request was cancelled, not failed
            }
    }
}

extension Animation {
    /// A photo that had to load fades in instead of popping over its spinner. One from the cache
    /// appears at once, so paging through groups by keyboard never waits for a fade.
    static func photoArrival(since start: ContinuousClock.Instant) -> Animation? {
        ContinuousClock.now - start > .milliseconds(50) ? .easeOut(duration: 0.25) : nil
    }
}

/// Fades a photo that's set to be deleted. Resting the pointer on it for a moment shows it in full
/// again, so it can be judged; a pointer just passing by changes nothing.
private struct Dimmed: ViewModifier {
    static let revealDelay = Duration.milliseconds(300)

    let isDimmed: Bool
    @State private var hovering = false
    @State private var revealed = false

    func body(content: Content) -> some View {
        content
            .opacity(isDimmed && !revealed ? 0.35 : 1)
            .animation(.easeOut(duration: revealed ? 0.25 : 0.15), value: revealed)
            .onHover { inside in
                hovering = inside
                if !inside { revealed = false }
            }
            .task(id: hovering && isDimmed) {
                guard hovering, isDimmed else { return }
                do {
                    try await Task.sleep(for: Self.revealDelay)
                    revealed = true
                } catch {}  // the pointer left in time
            }
    }
}

extension View {
    /// See `Dimmed`.
    func dimmed(_ isDimmed: Bool) -> some View { modifier(Dimmed(isDimmed: isDimmed)) }
}

/// Rank number: gold with a star for the winner, quiet glass for the rest.
struct RankBadge: View {
    let rank: Int

    var body: some View {
        if rank == 1 {
            Image(systemName: "star.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(.black)
                .frame(width: 26, height: 26)
                .background(Color.gold, in: .circle)
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                .accessibilityLabel(.accessibilityRankFirst)
        } else {
            Text(rank, format: .number)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .frame(minWidth: 26, minHeight: 26)
                .glassEffect(in: .circle)
                .accessibilityLabel(.accessibilityRank(rank: rank))
        }
    }
}

/// The one tag shape for captions: a capsule with an icon, as in the onboarding.
/// Chips are Liquid Glass; the standing chip is glass tinted gold, green or orange. `solid` chips
/// sit on an opaque fill instead, for places that are already glass, such as a popover.
struct CaptionChip: View {
    let text: String
    let symbol: String
    /// Tooltip and VoiceOver hint, when there is more to say than the text.
    var help: String?
    var standing: Standing?
    /// Glass tint for a chip that stands out like the standing does.
    var tint: Color?
    var solid = false
    /// Icon only; the text stays in the tooltip.
    var compact = false
    /// The icon's own color, e.g. which way a reason counts.
    var symbolColor: Color?

    var body: some View {
        let label = Group {
            if compact {
                icon.accessibilityLabel(text)  // as Text, so the chip is as tall as the others
            } else {
                Label {
                    Text(text)
                } icon: {
                    icon
                }
            }
        }
        .font(.caption.weight(standing == nil && tint == nil ? .medium : .bold))
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, compact ? 7 : 10)
        .padding(.vertical, 5)
        .help(help ?? text)
        .accessibilityHint(help ?? "")
        if solid {
            // Opaque: a translucent fill would let the popover's glass show through. A tint shows as the outline.
            label
                .background(Color(nsColor: .controlBackgroundColor), in: .capsule)
                .overlay { Capsule().strokeBorder(tint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.separator), lineWidth: tint == nil ? 1 : 1.5) }
        } else if let color = standing?.color ?? tint {
            label
                .foregroundStyle(standing == .best ? Color.black : .white)
                .glassEffect(.regular.tint(color), in: .capsule)
        } else {
            label.glassEffect(in: .capsule)
        }
    }

    private var icon: Text {
        let image = Text(Image(systemName: symbol))
        return symbolColor.map { image.foregroundStyle($0) } ?? image
    }
}

/// Shown only when a photo isn't fully on this Mac.
struct AvailabilityBadge: View {
    let id: String
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.availability[id] {
        case .iCloud:
            icon("icloud").help(.photoIcloudHelp)
        case .downloading(let progress):
            ProgressView(value: progress)
                .progressViewStyle(.circular)
                .controlSize(.mini)
                .padding(6)
                .glassEffect(in: .circle)
                .help(.photoDownloadingHelp)
        case .failed:
            icon("exclamationmark.icloud").help(.photoDownloadFailedHelp)
        case .local, nil:
            EmptyView()
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.caption.weight(.semibold))
            .frame(width: 24, height: 24)
            .glassEffect(in: .circle)
    }
}

/// Keep or delete on glass tinted green or red, like the other badges; click to flip.
struct VerdictBadge: View {
    let keep: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Image(systemName: keep ? "checkmark" : "trash")
                .font(.callout.weight(.bold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 30, height: 30)
                .glassEffect(.regular.tint(keep ? .green : .red).interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .help(keep ? .photoVerdictKeepingHelp : .photoVerdictDeletingHelp)
        .accessibilityLabel(keep ? .actionKeep : .actionDelete)
    }
}

/// Standing plus reasons, all as the same glass chips, never wider than offered. When space is tight,
/// reasons from the end fold into a "…" chip that shows them on hover, then the standing drops its
/// text, then the "…" goes. Reasons the user's own choices weigh more (`learned`) say so.
struct Explanation: View {
    let photo: RankedPhoto
    var learned: Set<Signal> = []
    /// Kept as the fun shot (`AppModel.showsFun`).
    var fun = false
    /// The width it gets, when the caller knows it. Then which chips fit is worked out from their measured widths
    /// and only those are built; otherwise `ViewThatFits` builds and lays out every combination, which on a
    /// group of many photos made showing and resizing slow.
    var width: CGFloat?

    private static let spacing: CGFloat = 6

    var body: some View {
        let reasons = reasons
        GlassEffectContainer(spacing: Self.spacing) {
            Group {
                if let width {
                    switch fit(reasons, in: width) {
                    case .chips(let count, let compact): chips(reasons, count, compact: compact)
                    case .standingOnly: standing(compact: true)
                    case .nothing: EmptyView()
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        ForEach((0...reasons.count).reversed(), id: \.self) { count in chips(reasons, count) }
                        chips(reasons, 0, compact: true)
                        standing(compact: true)
                        Color.clear.frame(width: 0, height: 0)  // not even the icon fits
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    enum Fit: Equatable {
        case chips(Int, compact: Bool)
        case standingOnly, nothing
    }

    /// The first of `ViewThatFits`'s choices whose chips fit in `width`.
    func fit(_ reasons: [ChipText], in width: CGFloat) -> Fit {
        func fits(_ chips: [CGFloat]) -> Bool { chips.reduce(0, +) + Self.spacing * CGFloat(chips.count - 1) <= width + 0.5 }
        let more = ChipWidths.of(MoreChip(hidden: []), key: "…")
        func widths(_ count: Int, compact: Bool) -> [CGFloat] {
            [ChipWidths.of(standing(compact: compact))] + (fun ? [ChipWidths.of(funChip(compact: compact))] : [])
                + reasons.prefix(count).map { ChipWidths.of(reasonChip($0)) } + (count < reasons.count ? [more] : [])
        }
        if let count = (0...reasons.count).reversed().first(where: { fits(widths($0, compact: false)) }) {
            return .chips(count, compact: false)
        }
        if fits(widths(0, compact: true)) { return .chips(0, compact: true) }
        return fits([ChipWidths.of(standing(compact: true))]) ? .standingOnly : .nothing
    }

    private func chips(_ reasons: [ChipText], _ count: Int, compact: Bool = false) -> some View {
        HStack(spacing: Self.spacing) {
            standing(compact: compact)
            if fun { funChip(compact: compact) }
            ForEach(reasons.prefix(count), id: \.text) { reasonChip($0) }
            if count < reasons.count { MoreChip(hidden: Array(reasons.dropFirst(count))) }
        }
    }

    private func standing(compact: Bool) -> CaptionChip {
        CaptionChip(
            text: String(localized: photo.standingTitle), symbol: photo.standing.symbol, standing: photo.standing, compact: compact)
    }

    private func funChip(compact: Bool) -> CaptionChip {
        CaptionChip(
            text: String(localized: .photoFun), symbol: "party.popper.fill", help: String(localized: .photoFunHelp), tint: .pink,
            compact: compact)
    }

    private func reasonChip(_ reason: ChipText) -> CaptionChip { reason.chip() }

    /// Reasons, each with its signal's symbol colored by which way it counts; learned ones in the brand color,
    /// saying so. Without reasons, one chip saying how close the call is.
    var reasons: [ChipText] {
        guard !photo.reasons.isEmpty else {
            return [ChipText(text: String(localized: photo.fallbackReason), symbol: photo.standing == .weaker ? "minus" : "equal")]
        }
        return photo.reasons.map { reason in
            let isLearned = learned.contains(reason.signal)
            return ChipText(
                text: reason.text, symbol: reason.symbol, help: isLearned ? photo.learnedExplanation(reason.signal) : nil, color: reason.color,
                tint: isLearned ? .brand : nil)
        }
    }
}

/// What a reason chip shows.
struct ChipText: Hashable {
    var text: String
    var symbol: String
    var help: String?
    /// The icon's color: which way the reason counts.
    var color: Color?
    /// The brand color for what Auslese learned from the user.
    var tint: Color?

    func chip(solid: Bool = false) -> CaptionChip {
        CaptionChip(text: text, symbol: symbol, help: help, tint: tint, solid: solid, symbolColor: color)
    }
}

/// How wide a chip is, measured once per kind of chip by laying it out on its own.
private enum ChipWidths {
    private static var cache: [String: CGFloat] = [:]

    static func of(_ chip: CaptionChip) -> CGFloat {
        of(chip, key: "\(chip.text)|\(chip.symbol)|\(chip.compact)|\(chip.standing != nil || chip.tint != nil)")
    }

    static func of(_ view: some View, key: String) -> CGFloat {
        if let width = cache[key] { return width }
        let width = NSHostingView(rootView: view).fittingSize.width
        cache[key] = width
        return width
    }
}

/// "…" for reasons that don't fit; resting the pointer on it shows them.
private struct MoreChip: View {
    let hidden: [ChipText]
    @State private var hovering = false

    var body: some View {
        Text(Image(systemName: "ellipsis"))  // as Text, so the chip is as tall as the others
            .font(.caption.weight(.bold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .glassEffect(.regular.interactive(), in: .capsule)
            .onHover { hovering = $0 }
            .popover(isPresented: $hovering, arrowEdge: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(hidden, id: \.text) { $0.chip(solid: true) }
                }
                .padding(10)
                // Solid instead of the system's glass, so the chips read like a plain list.
                .background(Color(nsColor: .windowBackgroundColor))
                .presentationBackground(Color(nsColor: .windowBackgroundColor))
            }
            .accessibilityLabel(hidden.map(\.text).formatted(.list(type: .and)))
    }
}

/// Pinch to zoom, drag to move around; the photo always fills its frame.
/// Always applied, with `zoom` nil where nothing zooms (the grid): the photo keeps its identity, so a layout
/// switch moves it instead of reloading it.
private struct ZoomPan: ViewModifier {
    let binding: Binding<Zoom>?
    /// The photo's size, for panning; without it a zoomed photo doesn't pan.
    let size: CGSize?
    @State private var start: Zoom?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var zoom: Zoom {
        get { binding?.wrappedValue ?? Zoom() }
        nonmutating set { binding?.wrappedValue = newValue }
    }

    func body(content: Content) -> some View {
        let zoom = zoom
        content
            // Not a GeometryReader: inside a ScrollView that would build every card again on every scrolled frame.
            .visualEffect { content, geometry in
                content.scaleEffect(zoom.scale).offset(zoom.offset(in: geometry.size))
            }
            .contentShape(.rect)
            .gesture(
                DragGesture()
                    .onChanged { value in
                        var next = start ?? zoom
                        if start == nil { start = zoom }
                        next.pan(by: value.translation, in: size ?? .zero)
                        self.zoom = next
                    }
                    .onEnded { _ in start = nil },
                isEnabled: binding != nil && zoom.isZoomed
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { value in
                        var next = start ?? zoom
                        if start == nil { start = zoom }
                        next.zoom(to: next.scale * value.magnification, around: CGPoint(x: value.startAnchor.x, y: value.startAnchor.y))
                        self.zoom = next
                    }
                    .onEnded { _ in start = nil },
                isEnabled: binding != nil
            )
            .clipShape(.rect(cornerRadius: 10))
            // Steps from the menu glide; a pinch or drag follows the fingers directly.
            .animation(start == nil && !reduceMotion ? .snappy(duration: 0.25) : nil, value: zoom)
    }
}

/// A photo at its own aspect ratio with rank, verdict, iCloud status and reasons, all inside the image.
/// The parent sizes it from `Mosaic`.
struct PhotoCard: View {
    let photo: RankedPhoto
    let rank: Int
    let group: PhotoGroup
    var maxPixel = 1024
    /// Dims a photo marked for deletion; off in Compare, where both photos are judged side by side.
    var dims = true
    /// Compare: zoom and pan shared with the other photo.
    var zoom: Binding<Zoom>?
    /// Its size, when the parent knows it: the chips then needn't try every combination (`Explanation.width`),
    /// and a zoomed photo can pan.
    var size: CGSize?

    @Environment(AppModel.self) private var model

    var body: some View {
        let keep = model.keeps(photo.id, in: group)
        let image = PhotoImage(
            id: photo.id, maxPixel: zoom?.wrappedValue.isZoomed == true ? AppModel.inspectPixel : maxPixel, cornerRadius: 10, fill: true)
        image.modifier(ZoomPan(binding: zoom, size: size))
            .dimmed(dims && !keep)
            .overlay(alignment: .topLeading) { RankBadge(rank: rank).padding(10) }
            .overlay(alignment: .topTrailing) { AvailabilityBadge(id: photo.id).padding(10) }
            .overlay(alignment: .bottom) {
                HStack(spacing: 8) {
                    // The card less its padding, the verdict badge and the spacing.
                    Explanation(
                        photo: photo, learned: model.learned(in: group), fun: model.showsFun(photo), width: size.map { $0.width - 20 - 30 - 8 })
                    VerdictBadge(keep: keep) { model.setKeep(!keep, photo: photo.id) }
                }
                .padding(10)
            }
            .contentShape(.rect)
            .onTapGesture(count: 2) {
                model.focusedPhoto = photo.id
                model.inspecting = true
            }
            .onTapGesture { model.focusedPhoto = photo.id }
            .animation(.snappy(duration: 0.2), value: keep)
            // One element for VoiceOver; the badges and chips are spoken in the label, clicks become actions.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                photo.spokenDescription(
                    rank: rank, of: group.photos.count, keep: keep, learned: model.learned(in: group), fun: model.showsFun(photo))
            )
            .accessibilityAction { model.focusedPhoto = photo.id }
            .accessibilityAction(named: keep ? .actionDelete : .actionKeep) { model.setKeep(!keep, photo: photo.id) }
            .accessibilityAction(named: .actionInspect) {
                model.focusedPhoto = photo.id
                model.inspecting = true
            }
            .contextMenu {
                Button(.actionKeep) { model.setKeep(true, photo: photo.id) }
                Button(.actionDelete) { model.setKeep(false, photo: photo.id) }
                Divider()
                Button(.actionInspect) {
                    model.focusedPhoto = photo.id
                    model.inspecting = true
                }
            }
            .modifier(FocusHighlight(id: photo.id))
    }
}

/// The focus ring, the lifted shadow and VoiceOver's "selected". Its own modifier, so moving the focus
/// doesn't evaluate every card again.
private struct FocusHighlight: ViewModifier {
    let id: String
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        let focused = model.focusedPhoto == id
        content
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.brand, lineWidth: focused ? 3 : 0) }
            .shadow(color: .black.opacity(focused ? 0.25 : 0.1), radius: focused ? 12 : 5, y: 3)
            .accessibilityAddTraits(focused ? [.isButton, .isSelected] : .isButton)
    }
}

#Preview("Captions", traits: .fixedLayout(width: 420, height: 230)) {
    VStack(alignment: .leading, spacing: 14) {
        Explanation(
            photo: RankedPhoto(
                id: "a", score: 3, standing: .best,
                reasons: [
                    Reason(signal: .eyesOpen, kind: .strength),
                    Reason(signal: .faceSharpness, kind: .strength),
                    Reason(signal: .exposure, kind: .strength),
                ]))
        Explanation(photo: RankedPhoto(id: "b", score: 2.8, standing: .good, reasons: []))
        Explanation(
            photo: RankedPhoto(
                id: "c", score: 1, standing: .weaker,
                reasons: [
                    Reason(signal: .eyesOpen, kind: .eyesClosed),
                    Reason(signal: .sharpness, kind: .weakness),
                ]),
            learned: [.eyesOpen])  // the user's choices made open eyes matter more
        Explanation(
            photo: RankedPhoto(id: "e", score: 1.5, standing: .weaker, reasons: [Reason(signal: .smile, kind: .weakness)]), fun: true)
        Explanation(
            photo: RankedPhoto(
                id: "d", score: 3, standing: .best,
                reasons: [
                    Reason(signal: .eyesOpen, kind: .strength),
                    Reason(signal: .faceSharpness, kind: .strength),
                    Reason(signal: .exposure, kind: .strength),
                ])
        )
        .frame(width: 300, alignment: .leading)
    }
    .padding()
}

#Preview("Hidden reasons (popover)", traits: .fixedLayout(width: 260, height: 150)) {
    // Glass over a photo-like backdrop, as the popover appears over the grid.
    VStack(alignment: .leading, spacing: 6) {
        ChipText(text: String(localized: .reasonBetterExposure), symbol: Signal.exposure.symbol, color: .green).chip(solid: true)
        ChipText(text: String(localized: .reasonLessSharp), symbol: Signal.sharpness.symbol, color: .orange, tint: .brand).chip(solid: true)
    }
    .padding(10)
    .glassEffect(in: .rect(cornerRadius: 14))
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.linearGradient(colors: [.orange, .pink, .brand], startPoint: .topLeading, endPoint: .bottomTrailing))
}

#Preview("Photo cards, narrow", traits: .fixedLayout(width: 560, height: 180)) {
    // Chips fold as cards shrink: reasons into "…", then the standing's text, then the "…".
    let group = PreviewSource.groups[0]
    HStack(spacing: 16) {
        ForEach(0..<3) { index in
            PhotoCard(photo: group.photos[index], rank: index + 1, group: group)
                .frame(width: [250, 150, 90][index], height: 140)
        }
    }
    .padding()
    .environment(AppModel.preview())
}

#Preview("Photo card", traits: .fixedLayout(width: 460, height: 420)) {
    let group = PreviewSource.groups[0]
    PhotoCard(photo: group.photos[0], rank: 1, group: group)
        .frame(width: 400, height: 300)
        .padding()
        .environment(AppModel.preview())
}
