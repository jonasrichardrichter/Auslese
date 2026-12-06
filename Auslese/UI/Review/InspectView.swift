//
//  InspectView.swift
//  Auslese
//
//  Created by Jonas Richard Richter on 05.12.26.
//  Copyright © 2026 Jonas Richard Richter.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

import SwiftUI

/// Full-window inspection. Click to toggle between fit and 100 %, Escape or Space to close.
struct InspectView: View {
    let photo: RankedPhoto
    let rank: Int
    let group: PhotoGroup

    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?
    @State private var zoomed = false
    @State private var failed = false

    var body: some View {
        let keep = model.keeps(photo.id, in: group)
        ZStack {
            Rectangle().fill(.black).ignoresSafeArea()

            if let image {
                if zoomed {
                    ScrollView([.horizontal, .vertical]) {
                        Image(decorative: image, scale: displayScale)
                            .onTapGesture { zoomed = false }
                    }
                    .defaultScrollAnchor(.center)
                } else {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .padding(24)
                        .onTapGesture { zoomed = true }
                }
            } else if failed {
                Image(systemName: "photo.badge.exclamationmark")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
            } else if case .downloading(let progress) = model.availability[photo.id] {
                ProgressView(value: progress) { Text(.photoDownloadingHelp) }
                    .frame(width: 220)
            } else {
                ProgressView()
            }

            VStack {
                HStack(spacing: 12) {
                    RankBadge(rank: rank)
                    Explanation(photo: photo, learned: model.preferences.learned, fun: model.showsFun(photo))
                    Label(status, systemImage: statusSymbol)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                    Button(.actionClose, systemImage: "xmark") { model.inspecting = false }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .keyboardShortcut(.cancelAction)
                }
                .padding(14)
                .glassEffect(in: .rect(cornerRadius: 18))

                Spacer()

                HStack(spacing: 12) {
                    VerdictSwitch(keep: keep, showsKeys: false) { model.setKeep($0) }
                    Label(
                        zoomed ? .inspectZoomActual : .inspectZoomFit,
                        systemImage: zoomed ? "plus.magnifyingglass" : "arrow.down.right.and.arrow.up.left"
                    )
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .animation(.snappy(duration: 0.2), value: zoomed)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .glassEffect(in: .capsule)
                }
                .controlSize(.large)
            }
            .padding(20)
        }
        .environment(\.colorScheme, .dark)
        .task(id: photo.id) {
            (image, zoomed, failed) = (nil, false, false)
            let start = ContinuousClock.now
            let loaded = await model.image(photo.id, maxPixel: AppModel.inspectPixel)
            withAnimation(.photoArrival(since: start)) { image = loaded }
            failed = image == nil && !Task.isCancelled  // closed or moved on: cancelled, not failed
        }
    }

    private var statusSymbol: String {
        switch model.availability[photo.id] {
        case .iCloud: "icloud"
        case .downloading: "icloud.and.arrow.down"
        case .failed: "exclamationmark.icloud"
        case .local, nil: "desktopcomputer"
        }
    }

    private var status: LocalizedStringResource {
        switch model.availability[photo.id] {
        case .iCloud: .inspectStatusIcloud
        case .downloading(let progress): .inspectStatusDownloading(progress: progress.formatted(.percent.precision(.fractionLength(0))))
        case .failed: .inspectStatusFailed
        case .local, nil: .inspectStatusLocal
        }
    }
}

#Preview("Inspect", traits: .fixedLayout(width: 1100, height: 760)) {
    let group = PreviewSource.groups[0]
    InspectView(photo: group.photos[0], rank: 1, group: group).environment(AppModel.preview())
}
